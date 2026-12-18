function Write-CertificateToHost {
    # Displays the main information of a certificate, then validates its chain on this computer
    # (ExtraCertificates are used as intermediates, e.g. the other certificates of a P7B).
    Param(
        [Parameter(Mandatory)]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$Certificate,
        [System.Security.Cryptography.X509Certificates.X509Certificate2[]]$ExtraCertificates,
        [switch]$SkipChainCheck
    )
    $oCert = $Certificate

    $hCertificateInfo = [ordered]@{ Subject = $oCert.Subject }
    $aValueColors = @()

    # Subject alternative names: one per line, grouped by type (DNS and IP first, then the
    # others in the certificate order)
    $aSAN = @(try { Get-CertificateSAN -Certificate $oCert -AsList } catch { })
    if ($aSAN.Count -gt 0) {
        $hSANLabels = [ordered]@{ DNS_NAME = "DNS"; IP_ADDRESS = "IP"; RFC822_NAME = "Email"; USER_PRINCIPLE_NAME = "UPN"; URL = "URL" }
        $aSANLines = foreach ($sType in $hSANLabels.Keys) {
            $aSAN | Where-Object { $_.Type -eq $sType } | ForEach-Object { "{0,-6}{1}" -f $hSANLabels[$sType], $_.Value }
        }
        $aSANLines += @($aSAN | Where-Object { -not $hSANLabels.Contains($_.Type) } | ForEach-Object { "{0} {1}" -f $_.Type, $_.Value })
        $sSANProperty = "SAN ($($aSAN.Count))"
        $hCertificateInfo[$sSANProperty] = $aSANLines
        $aValueColors += @{ Property = $sSANProperty; Color = 'Cyan'; Pattern = '(?s)^.*$' }
    } else {
        $hCertificateInfo['SAN'] = "(none)"
        $aValueColors += @{ Property = 'SAN'; Color = 'Yellow'; Pattern = '(?s)^.*$' }
    }

    $bSelfSigned = ($oCert.Subject -eq $oCert.Issuer)
    $hCertificateInfo['Issuer'] = $oCert.Issuer + $(if ($bSelfSigned) { "   (self-signed)" } else { "" })
    $hCertificateInfo['Serial number'] = $oCert.SerialNumber
    $hCertificateInfo['Valid from'] = $oCert.NotBefore

    $iDaysLeft = [int][Math]::Floor(($oCert.NotAfter - (Get-Date)).TotalDays)
    $sExpiry, $cExpiry = if ($oCert.NotAfter -lt (Get-Date)) {
        ("{0}   (expired)" -f $oCert.NotAfter), [System.ConsoleColor]::Red
    } elseif ($oCert.NotBefore -gt (Get-Date)) {
        ("{0}   (not yet valid)" -f $oCert.NotAfter), [System.ConsoleColor]::Yellow
    } elseif ($iDaysLeft -lt 30) {
        ("{0}   ({1} days left)" -f $oCert.NotAfter, $iDaysLeft), [System.ConsoleColor]::Yellow
    } else {
        ("{0}   ({1} days left)" -f $oCert.NotAfter, $iDaysLeft), [System.ConsoleColor]::Green
    }
    $hCertificateInfo['Valid to'] = $sExpiry
    $aValueColors += @{ Property = 'Valid to'; Color = $cExpiry; Pattern = '(?s)^.*$' }

    $hCertificateInfo['Thumbprint (SHA1)'] = $oCert.Thumbprint
    $oSHA256 = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hCertificateInfo['SHA256'] = ($oSHA256.ComputeHash($oCert.RawData) | ForEach-Object { $_.ToString("X2") }) -join ""
    } finally {
        $oSHA256.Dispose()
    }

    # Public key: PublicKey.Key does not support ECC keys on .NET Framework
    $iKeySize = $null
    try {
        $iKeySize = $oCert.PublicKey.Key.KeySize
    } catch {
        try { $iKeySize = [System.Security.Cryptography.X509Certificates.ECDsaCertificateExtensions]::GetECDsaPublicKey($oCert).KeySize } catch {}
    }
    $sKeyAlgo = if ($oCert.PublicKey.Oid.FriendlyName) { $oCert.PublicKey.Oid.FriendlyName } else { $oCert.PublicKey.Oid.Value }
    $hCertificateInfo['Public key'] = $sKeyAlgo + $(if ($iKeySize) { " $iKeySize bits" } else { "" })
    $hCertificateInfo['Signature algorithm'] = $oCert.SignatureAlgorithm.FriendlyName

    foreach ($oExt in $oCert.Extensions) {
        if ($oExt -is [System.Security.Cryptography.X509Certificates.X509KeyUsageExtension]) {
            $hCertificateInfo['Key usage'] = $oExt.KeyUsages.ToString()
        } elseif ($oExt -is [System.Security.Cryptography.X509Certificates.X509EnhancedKeyUsageExtension]) {
            $aEKU = foreach ($oOid in $oExt.EnhancedKeyUsages) {
                if ($oOid.FriendlyName) { "{0} ({1})" -f $oOid.FriendlyName, $oOid.Value } else { $oOid.Value }
            }
            $hCertificateInfo['Enhanced key usage'] = $aEKU
        } elseif ($oExt -is [System.Security.Cryptography.X509Certificates.X509BasicConstraintsExtension]) {
            $sBC = if ($oExt.CertificateAuthority) {
                "Certification authority" + $(if ($oExt.HasPathLengthConstraint) { " (path length $($oExt.PathLengthConstraint))" } else { "" })
            } else {
                "End entity"
            }
            $hCertificateInfo['Basic constraints'] = $sBC
        }
    }

    $oTemplate = Get-CertificateTemplate -Certificate $oCert -WarningAction SilentlyContinue
    if ($oTemplate -and ($oTemplate.Name -or $oTemplate.OID)) {
        $sTemplate = if ($oTemplate.Name) { $oTemplate.Name } else { $oTemplate.OID }
        if ($null -ne $oTemplate.MajorVersion) { $sTemplate += " (v$($oTemplate.MajorVersion).$($oTemplate.MinorVersion))" }
        $hCertificateInfo['Template'] = $sTemplate
    }
    $hCertificateInfo['Subject key ID'] = Get-CertificateSKI -Certificate $oCert
    $hCertificateInfo['Authority key ID'] = Get-CertificateAKI -Certificate $oCert
    try {
        $oURLs = Get-CertificateURL -Cert $oCert -WarningAction SilentlyContinue
        $hCertificateInfo['CRL (CDP)'] = $oURLs.CDP
        $hCertificateInfo['CA issuers (AIA)'] = $oURLs.AIA
        $hCertificateInfo['OCSP'] = $oURLs.OCSP
    } catch {
        Write-Verbose "Cannot read certificate URLs: $_"
    }
    $hCertificateInfo['Private key'] = if ($oCert.HasPrivateKey) { "Yes" } else { "No" }
    # The dialog framework sizes the separators to the content; the rows are only drawn, not invoked
    $hValueColors = @{}
    foreach ($hColor in $aValueColors) { $hValueColors[$hColor.Property] = $hColor.Color }
    $aRows = @(New-CLIDialogSeparator -Text "Certificate" -AutoLength)
    foreach ($sProperty in $hCertificateInfo.Keys) {
        $aValueLines = @(@($hCertificateInfo[$sProperty]) | Where-Object { $null -ne $_ -and "$_" -ne "" } | ForEach-Object { "$_" })
        if ($aValueLines.Count -eq 0) { continue }
        $hPropertyParameters = @{
            Header = $sProperty
            Text = $aValueLines
            HeaderForegroundColor = [System.ConsoleColor]::Green
        }
        if ($hValueColors.ContainsKey($sProperty)) { $hPropertyParameters.TextForegroundColor = $hValueColors[$sProperty] }
        $aRows += New-CLIDialogProperty @hPropertyParameters
    }
    if ($SkipChainCheck) { $aRows += New-CLIDialogSeparator -AutoLength }
    $oDialog = New-CLIDialog -Rows $aRows
    $iSeparatorWidth = $oDialog.GetTextWidth()
    Write-Host ""
    $oDialog.DrawStatic()
    if ($SkipChainCheck) { return }

    # Chain validation on this computer (revocation checked online, may take a few seconds)
    (New-CLIDialogSeparator -Text "Chain check" -AutoLength).Draw($iSeparatorWidth)
    $oChain = New-Object System.Security.Cryptography.X509Certificates.X509Chain
    try {
        $oChain.ChainPolicy.RevocationMode = [System.Security.Cryptography.X509Certificates.X509RevocationMode]::Online
        $oChain.ChainPolicy.RevocationFlag = [System.Security.Cryptography.X509Certificates.X509RevocationFlag]::ExcludeRoot
        $oChain.ChainPolicy.UrlRetrievalTimeout = New-TimeSpan -Seconds 15
        foreach ($oExtra in $ExtraCertificates) {
            if ($oExtra.Thumbprint -ne $oCert.Thumbprint) { $oChain.ChainPolicy.ExtraStore.Add($oExtra) | Out-Null }
        }
        $bValid = $oChain.Build($oCert)
        $sIndent = ""
        foreach ($oElement in $oChain.ChainElements) {
            $aStatus = @($oElement.ChainElementStatus | Where-Object { $_.Status -ne "NoError" })
            $sLine = "{0}{1}" -f $sIndent, $oElement.Certificate.Subject
            if ($aStatus.Count -gt 0) { Write-Host $sLine -ForegroundColor Yellow } else { Write-Host $sLine }
            foreach ($oStatus in $aStatus) {
                Write-Host ("{0}  ! {1}" -f $sIndent, $oStatus.StatusInformation.Trim()) -ForegroundColor Yellow
            }
            $sIndent += "  "
        }
        if ($bValid) {
            Write-Host "The certificate chain is valid on this computer." -ForegroundColor Green
        } else {
            Write-Host "The certificate chain does not validate on this computer." -ForegroundColor Yellow
        }
    } catch {
        Write-Host "Chain check failed: $_" -ForegroundColor Yellow
    } finally {
        $oChain.Reset()
    }
    (New-CLIDialogSeparator -AutoLength).Draw($iSeparatorWidth)
    Write-Host ""
}
