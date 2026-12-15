function Read-CertificateFile {
    # Loads every certificate held by a file: PEM (one or several blocks), DER, P7B or PFX/P12.
    # A PFX is first opened without password, then the password is asked.
    # Returns the certificates (nothing when the user gives up on the PFX password).
    Param(
        [Parameter(Mandatory)]
        [string]$Path
    )
    $sPath = $Path.Trim().Trim('"').Trim("'")
    if (-not (Test-Path -LiteralPath $sPath -PathType Leaf)) {
        throw "Certificate file not found: $sPath"
    }
    $sPath = (Resolve-Path -LiteralPath $sPath).ProviderPath

    if ([IO.Path]::GetExtension($sPath) -ieq '.p15') {
        $aData = [IO.File]::ReadAllBytes($sPath)
        if ($aData.Length -ge 8 -and [BitConverter]::ToUInt32($aData, 0) -eq 1 -and
            [BitConverter]::ToUInt32($aData, 4) -eq 1) {
            $aData = Get-ApcP15Content -Data $aData
        }
        Get-CertificateFromPkcs15 -Data $aData
        return
    }

    $oCollection = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2Collection

    # PEM: read every block (.NET only reads the first one of a bundle). A block can hold a
    # single certificate or a PKCS#7 (the Windows PKI writes P7B files with a CERTIFICATE header).
    $sText = [System.IO.File]::ReadAllText($sPath)
    if ($sText -match '-----BEGIN (CERTIFICATE|PKCS7)-----') {
        $sPemRegex = '-----BEGIN (?:CERTIFICATE|PKCS7)-----([A-Za-z0-9+/=\s]+?)-----END (?:CERTIFICATE|PKCS7)-----'
        foreach ($oMatch in [regex]::Matches($sText, $sPemRegex)) {
            $oCollection.Import([Convert]::FromBase64String(($oMatch.Groups[1].Value -replace '\s', '')))
        }
        foreach ($oCert in $oCollection) { $oCert }
        return
    }

    $eType = try {
        [System.Security.Cryptography.X509Certificates.X509Certificate2]::GetCertContentType($sPath)
    } catch {
        [System.Security.Cryptography.X509Certificates.X509ContentType]::Unknown
    }
    if ($eType -eq [System.Security.Cryptography.X509Certificates.X509ContentType]::Pfx) {
        $sPassword = ""
        $bAsked = $false
        while ($true) {
            try {
                $oCollection.Import($sPath, $sPassword, [System.Security.Cryptography.X509Certificates.X509KeyStorageFlags]::DefaultKeySet)
                break
            } catch {
                if ($bAsked) {
                    Write-Host "Cannot open the PFX with this password." -ForegroundColor Red
                    $sRetry = Invoke-YesNoCLIDialog -YN -Message "Try another password?"
                    if ($sRetry -ne "Yes") { return }
                }
                $ssPassword = Read-Host -AsSecureString -Prompt "PFX password"
                $pBSTR = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($ssPassword)
                try {
                    $sPassword = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($pBSTR)
                } finally {
                    [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pBSTR)
                }
                $bAsked = $true
            }
        }
    } else {
        try { $oCollection.Import($sPath) } catch { Write-Verbose "Collection import failed: $_" }
        if ($oCollection.Count -eq 0) {
            # Gives a meaningful error when the file is not a certificate
            $oCollection.Add((New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($sPath))) | Out-Null
        }
    }
    foreach ($oCert in $oCollection) { $oCert }
}
