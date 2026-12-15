function Restore-EPOConsoleCertificate {
    <#
    .SYNOPSIS
        Puts back a backup of the ePO console keystore made by Set-EPOConsoleCertificate

    .DESCRIPTION
        Works on the ePO server through a PowerShell remoting session. The backup must be a
        "<keystore>.<date>.bak" file of the keystore folder (Get-EPOConsoleCertificate lists them),
        and must open with the keystore password of server.xml (checked with the keytool of the ePO
        JRE, on the server). Its content is then written into the current keystore file (permissions
        kept). The backup is kept.

        Like after Set-EPOConsoleCertificate, the console presents the restored certificate after a
        restart of the Application Server service (Restart-EPOApplicationServer).

    .PARAMETER Session
        PowerShell remoting session to the ePO server (administrator rights needed).

    .PARAMETER BackupPath
        Path of the backup on the ePO server.

    .OUTPUTS
        [PSCustomObject]. Success, Error, KeystorePath, BackupPath, Thumbprint.

    .EXAMPLE
        $c = Get-EPOConsoleCertificate -Session $s
        Restore-EPOConsoleCertificate -Session $s -BackupPath $c.Backups[0].Path
        Restart-EPOApplicationServer -Session $s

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
        [string]$BackupPath
    )
    $oResult = Invoke-Command -Session $Session -ArgumentList (Get-EPOConsoleRemoteHelper), $BackupPath -ScriptBlock {
        param($Helper, $BackupPath)
        $ErrorActionPreference = 'Stop'
        . ([scriptblock]::Create($Helper))
        $hResult = [ordered]@{ Success = $false; Error = $null; KeystorePath = $null; BackupPath = $BackupPath; Thumbprint = $null }
        $sWork = Join-Path $env:TEMP ('epocert_' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $sWork
        try {
            $oConfig = Get-EpoConsoleConfig
            $hResult.KeystorePath = $oConfig.KeystorePath
            $sFolder = Split-Path -Parent $oConfig.KeystorePath
            $sName = Split-Path -Leaf $oConfig.KeystorePath
            if (-not (Test-Path -LiteralPath $BackupPath -PathType Leaf)) { throw "Backup not found: $BackupPath" }
            $oBackup = Get-Item -LiteralPath $BackupPath
            if ($oBackup.DirectoryName -ne $sFolder -or $oBackup.Name -notlike "$sName.*.bak") { throw "$BackupPath is not a backup of $($oConfig.KeystorePath)." }
            $env:EPO_KS_PASS = $oConfig.Password
            $aStore = @('-storepass:env', 'EPO_KS_PASS')
            $aKeys = @(Get-EpoKeystoreEntry $oConfig.Keytool $BackupPath $oConfig.KeystoreType $aStore | Where-Object Type -eq 'PrivateKeyEntry')
            $sAlias = if ($oConfig.KeyAlias) { $oConfig.KeyAlias } elseif ($aKeys.Count -gt 0) { $aKeys[0].Alias }
            if (-not $sAlias) { throw 'The backup holds no private key.' }
            $aRaw = Export-EpoKeystoreCertificate $oConfig.Keytool $BackupPath $oConfig.KeystoreType $sAlias $aStore $sWork
            $hResult.Thumbprint = (New-Object System.Security.Cryptography.X509Certificates.X509Certificate2(, [byte[]]$aRaw)).Thumbprint
            $aBackup = [IO.File]::ReadAllBytes($BackupPath)
            [IO.File]::WriteAllBytes($oConfig.KeystorePath, $aBackup)
            $hResult.Success = $true
        } catch {
            $hResult.Error = $_.Exception.Message
        } finally {
            Remove-Item Env:\EPO_KS_PASS -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $sWork -Recurse -Force -ErrorAction SilentlyContinue
        }
        [pscustomobject]$hResult
    }
    return ($oResult | Select-Object -Property * -ExcludeProperty PSComputerName, RunspaceId, PSShowComputerName)
}
