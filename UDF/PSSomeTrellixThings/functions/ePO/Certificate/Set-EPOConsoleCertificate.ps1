function Set-EPOConsoleCertificate {
    <#
    .SYNOPSIS
        Replaces the certificate of the ePO console with the certificate and private key of a PFX

    .DESCRIPTION
        Works on the ePO server through a PowerShell remoting session, without the console:
        1. The PFX is opened here to check it holds one certificate with a private key, and an RSA
           key when the HTTPS connector is declared for RSA (the default of ePO).
        2. The PFX is copied to a temporary folder of the server.
        3. A copy of the current keystore (Server\keystore\server.keystore) is made; its private key
           entry is removed (the one named by the connector, or every private key entry when the
           connector names none, so that Tomcat finds only the new key) and the key of the PFX is
           imported under the same alias ("mykey" on a default installation) with the keytool of the
           ePO JRE. The other entries (Orion CA "cacert"...) are kept. The keystore and key passwords
           are read from server.xml on the server and given to keytool through environment
           variables: they never leave the server and never appear on a command line.
        4. The new keystore is checked (alias, certificate thumbprint, chain length).
        5. The current keystore is saved beside it (server.keystore.<yyyyMMdd-HHmmss>.bak), then the
           new content is written into the existing file (its permissions are kept).
        The temporary files are overwritten and deleted.

        Tomcat reads its certificate when it starts: the console keeps presenting the previous
        certificate until the Application Server service restarts (Restart-EPOApplicationServer).
        Restore-EPOConsoleCertificate puts a backup back.

        The private key goes from the PFX to the keystore: the PKCS#1 key file that the console page
        "Server Certificate" asks for is not needed.

    .PARAMETER Session
        PowerShell remoting session to the ePO server (administrator rights needed).

    .PARAMETER PfxPath
        Path of the PFX on this computer.

    .PARAMETER Password
        Password of the PFX (empty or $null when it has none).

    .OUTPUTS
        [PSCustomObject]. Success, Error, KeystorePath, BackupPath, KeyAlias, Thumbprint,
        ChainLength, RemovedAliases, ServiceName.

    .EXAMPLE
        $r = Set-EPOConsoleCertificate -Session $s -PfxPath C:\certs\epo.pfx -Password $pwd
        if ($r.Success) { Restart-EPOApplicationServer -Session $s }

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0

        CHANGELOG:

        Version 1.0.0 - 2026-12-15 - Loïc Ade
            - Initial release
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Runspaces.PSSession]$Session,
        [Parameter(Mandatory)]
        [string]$PfxPath,
        [securestring]$Password
    )
    if (-not (Test-Path -LiteralPath $PfxPath -PathType Leaf)) { throw "PFX file not found: $PfxPath" }

    # 1. Local checks: one certificate with a private key, its key algorithm and thumbprint
    $sPlain = ""
    if ($Password) {
        $pBSTR = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($Password)
        try { $sPlain = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($pBSTR) } finally { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pBSTR) }
    }
    $oCollection = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2Collection
    # EphemeralKeySet (.NET Framework 4.7.2+): the key is not written to a key container of this computer
    $eFlags = [System.Security.Cryptography.X509Certificates.X509KeyStorageFlags]::DefaultKeySet
    if ([Enum]::GetNames([System.Security.Cryptography.X509Certificates.X509KeyStorageFlags]) -contains 'EphemeralKeySet') {
        $eFlags = [System.Security.Cryptography.X509Certificates.X509KeyStorageFlags]::EphemeralKeySet
    }
    try {
        $oCollection.Import($PfxPath, $sPlain, $eFlags)
    } catch {
        throw "Cannot open the PFX $PfxPath (wrong password?): $($_.Exception.Message)"
    } finally { $sPlain = $null }
    $aWithKey = @($oCollection | Where-Object HasPrivateKey)
    if ($aWithKey.Count -ne 1) { throw "The PFX must hold exactly one certificate with a private key ($($aWithKey.Count) found)." }
    $oLeaf = $aWithKey[0]
    $sThumbprint = $oLeaf.Thumbprint
    $bRsa = $oLeaf.PublicKey.Oid.Value -eq '1.2.840.113549.1.1.1'
    $iCertificates = $oCollection.Count
    foreach ($oItem in $oCollection) { $oItem.Reset() }

    $sRemotePfx = Invoke-Command -Session $Session -ErrorAction Stop -ScriptBlock {
        $sFolder = Join-Path $env:TEMP ('epocert_' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $sFolder
        Join-Path $sFolder 'deploy.pfx'
    }
    try {
        # 2. Copy of the PFX (through the encrypted remoting channel)
        Copy-Item -LiteralPath $PfxPath -Destination $sRemotePfx -ToSession $Session -Force -ErrorAction Stop

        $oResult = Invoke-Command -Session $Session -ArgumentList (Get-EPOConsoleRemoteHelper), $sRemotePfx, $Password, $sThumbprint, $bRsa -ScriptBlock {
            param($Helper, $PfxPath, [System.Security.SecureString]$PfxPassword, $Thumbprint, [bool]$Rsa)
            $ErrorActionPreference = 'Stop'
            . ([scriptblock]::Create($Helper))
            $hResult = [ordered]@{
                Success = $false; Error = $null; KeystorePath = $null; BackupPath = $null; KeyAlias = $null
                Thumbprint = $null; ChainLength = $null; RemovedAliases = @(); ServiceName = $null
            }
            $sWork = Split-Path -Parent $PfxPath
            try {
                $oConfig = Get-EpoConsoleConfig
                $hResult.KeystorePath = $oConfig.KeystorePath
                $hResult.ServiceName = $oConfig.ServiceName
                if ($oConfig.KeyType -eq 'RSA' -and -not $Rsa) { throw 'The HTTPS connector of the console is declared for an RSA key: the certificate must have an RSA key.' }

                # Passwords for keytool, through environment variables (a PFX without password goes
                # through an empty password file: Windows PowerShell deletes an empty environment variable)
                $env:EPO_KS_PASS = $oConfig.Password
                $env:EPO_KEY_PASS = $oConfig.KeyPassword
                $sPfxPlain = ""
                if ($PfxPassword) {
                    $pBSTR = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($PfxPassword)
                    try { $sPfxPlain = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($pBSTR) } finally { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pBSTR) }
                }
                if ($sPfxPlain) {
                    $env:EPO_PFX_PASS = $sPfxPlain
                    $aPfxList = @('-storepass:env', 'EPO_PFX_PASS'); $aPfxSource = @('-srcstorepass:env', 'EPO_PFX_PASS')
                } else {
                    $sEmpty = Join-Path $sWork 'empty.txt'
                    [IO.File]::WriteAllText($sEmpty, '')
                    $aPfxList = @('-storepass:file', $sEmpty); $aPfxSource = @('-srcstorepass:file', $sEmpty)
                }
                $sPfxPlain = $null
                $aStore = @('-storepass:env', 'EPO_KS_PASS')

                # Private key entry of the PFX
                $aPfxKeys = @(Get-EpoKeystoreEntry $oConfig.Keytool $PfxPath 'PKCS12' $aPfxList | Where-Object Type -eq 'PrivateKeyEntry')
                if ($aPfxKeys.Count -ne 1) { throw "keytool finds $($aPfxKeys.Count) private key(s) in the PFX, one is expected." }

                # 3. Work copy of the keystore: remove the key entry, import the new one under the same alias
                $sNew = Join-Path $sWork ([IO.Path]::GetFileName($oConfig.KeystorePath))
                Copy-Item -LiteralPath $oConfig.KeystorePath -Destination $sNew
                $aEntries = @(Get-EpoKeystoreEntry $oConfig.Keytool $sNew $oConfig.KeystoreType $aStore)
                $aCurrentKeys = @($aEntries | Where-Object Type -eq 'PrivateKeyEntry' | Select-Object -ExpandProperty Alias)
                $sAlias = if ($oConfig.KeyAlias) { $oConfig.KeyAlias } elseif ($aCurrentKeys.Count -gt 0) { $aCurrentKeys[0] } else { 'mykey' }
                $aRemove = if ($oConfig.KeyAlias) { @($aEntries | Where-Object Alias -eq $oConfig.KeyAlias | Select-Object -ExpandProperty Alias) } else { $aCurrentKeys }
                foreach ($sRemove in $aRemove) {
                    $oDelete = Invoke-EpoKeytool $oConfig.Keytool (@('-delete', '-alias', $sRemove, '-keystore', $sNew, '-storetype', $oConfig.KeystoreType) + $aStore)
                    if ($oDelete.ExitCode -ne 0) { throw "keytool cannot remove the entry '$sRemove': $($oDelete.Output)" }
                }
                $hResult.RemovedAliases = @($aRemove)
                $oImport = Invoke-EpoKeytool $oConfig.Keytool (@('-importkeystore', '-noprompt',
                    '-srckeystore', $PfxPath, '-srcstoretype', 'PKCS12', '-srcalias', $aPfxKeys[0].Alias) + $aPfxSource + @(
                    '-destkeystore', $sNew, '-deststoretype', $oConfig.KeystoreType, '-destalias', $sAlias,
                    '-deststorepass:env', 'EPO_KS_PASS', '-destkeypass:env', 'EPO_KEY_PASS'))
                if ($oImport.ExitCode -ne 0) { throw "keytool cannot import the key of the PFX: $($oImport.Output)" }

                # 4. Checks: the new entry holds the expected certificate
                $aRaw = Export-EpoKeystoreCertificate $oConfig.Keytool $sNew $oConfig.KeystoreType $sAlias $aStore $sWork
                $oImported = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2(, [byte[]]$aRaw)
                if ($oImported.Thumbprint -ne $Thumbprint) { throw "The new keystore holds $($oImported.Thumbprint), not the certificate of the PFX ($Thumbprint)." }
                $oDetail = Invoke-EpoKeytool $oConfig.Keytool (@('-list', '-v', '-alias', $sAlias, '-keystore', $sNew, '-storetype', $oConfig.KeystoreType) + $aStore)
                if ($oDetail.Output -match 'Certificate chain length:\s*(\d+)') { $hResult.ChainLength = [int]$Matches[1] }
                $aKeysAfter = @(Get-EpoKeystoreEntry $oConfig.Keytool $sNew $oConfig.KeystoreType $aStore | Where-Object Type -eq 'PrivateKeyEntry')
                if (-not $oConfig.KeyAlias -and $aKeysAfter.Count -ne 1) { throw "The new keystore holds $($aKeysAfter.Count) private keys, one is expected." }

                # 5. Backup, then the new content written into the existing file (permissions kept)
                $sBackup = '{0}.{1}.bak' -f $oConfig.KeystorePath, (Get-Date -Format 'yyyyMMdd-HHmmss')
                Copy-Item -LiteralPath $oConfig.KeystorePath -Destination $sBackup
                $hResult.BackupPath = $sBackup
                $aNew = [IO.File]::ReadAllBytes($sNew)
                [IO.File]::WriteAllBytes($oConfig.KeystorePath, $aNew)
                $oSha = [System.Security.Cryptography.SHA256]::Create()
                try {
                    if ([Convert]::ToBase64String($oSha.ComputeHash([IO.File]::ReadAllBytes($oConfig.KeystorePath))) -ne [Convert]::ToBase64String($oSha.ComputeHash($aNew))) {
                        [IO.File]::WriteAllBytes($oConfig.KeystorePath, [IO.File]::ReadAllBytes($sBackup))
                        throw 'The keystore could not be written correctly; the previous one was put back.'
                    }
                } finally { $oSha.Dispose() }
                $hResult.KeyAlias = $sAlias
                $hResult.Thumbprint = $oImported.Thumbprint
                $hResult.Success = $true
            } catch {
                $hResult.Error = $_.Exception.Message
            } finally {
                Remove-Item Env:\EPO_KS_PASS, Env:\EPO_KEY_PASS, Env:\EPO_PFX_PASS -ErrorAction SilentlyContinue
            }
            [pscustomobject]$hResult
        }
    } finally {
        # Temporary folder of the server: files overwritten with zeros, then deleted
        Invoke-Command -Session $Session -ArgumentList (Split-Path -Parent $sRemotePfx) -ScriptBlock {
            param($Folder)
            foreach ($oFile in Get-ChildItem -LiteralPath $Folder -File -ErrorAction SilentlyContinue) {
                try { [IO.File]::WriteAllBytes($oFile.FullName, (New-Object byte[] $oFile.Length)) } catch {}
            }
            Remove-Item -LiteralPath $Folder -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    $oResult | Add-Member -NotePropertyName CertificateCount -NotePropertyValue $iCertificates -Force
    return ($oResult | Select-Object -Property * -ExcludeProperty PSComputerName, RunspaceId, PSShowComputerName)
}
