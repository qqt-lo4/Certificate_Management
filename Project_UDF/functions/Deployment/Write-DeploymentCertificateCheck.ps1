function Write-DeploymentCertificateCheck {
    # Shows the certificate about to be deployed and warns when it does not look right for the
    # server: expired, chain not valid on this computer, server name missing from the SAN, and
    # (CheckServerAuthentication) usages that do not allow TLS server authentication.
    Param(
        [Parameter(Mandatory)]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$Certificate,
        [Parameter(Mandatory)]
        [string]$ServerName,
        [string]$ChainHint,             # product-specific advice shown when the chain does not validate
        [switch]$CheckServerAuthentication
    )
    $oNewCert = $Certificate
    $aDNS = @(Get-CertificateSAN -Certificate $oNewCert -AsList | Where-Object { $_.Type -eq "DNS_NAME" } | ForEach-Object { $_.Value })
    Write-Host ""
    Write-Host "------------------------ Certificate to deploy ------------------------" -ForegroundColor Blue
    [pscustomobject][ordered]@{
        Subject     = $oNewCert.Subject
        'SAN (DNS)' = $aDNS -join ', '
        Issuer      = $oNewCert.Issuer
        Valid       = '{0} -> {1}' -f $oNewCert.NotBefore, $oNewCert.NotAfter
        Thumbprint  = $oNewCert.Thumbprint
    } | Format-ListCustom -PropertiesColor Green
    Write-Host "-----------------------------------------------------------------------" -ForegroundColor Blue
    if ($oNewCert.NotAfter -lt (Get-Date)) {
        Write-Host "Warning: this certificate is expired." -ForegroundColor Yellow
    }
    try {
        $oChain = New-Object System.Security.Cryptography.X509Certificates.X509Chain
        $oChain.ChainPolicy.RevocationMode = [System.Security.Cryptography.X509Certificates.X509RevocationMode]::Online
        $oChain.ChainPolicy.RevocationFlag = [System.Security.Cryptography.X509Certificates.X509RevocationFlag]::ExcludeRoot
        if (-not $oChain.Build($oNewCert)) {
            Write-Host "Warning: the certificate chain does not validate on this computer:" -ForegroundColor Yellow
            foreach ($oElement in $oChain.ChainElements) {
                foreach ($oStatus in $oElement.ChainElementStatus) {
                    Write-Host ("  {0} : {1}" -f $oElement.Certificate.Subject, $oStatus.StatusInformation.Trim()) -ForegroundColor Yellow
                }
            }
            if ($ChainHint) { Write-Host "  $ChainHint" -ForegroundColor Yellow }
        }
    } catch {
        Write-Verbose "Chain check failed: $_"
    }
    # Matches the entered name as-is (wildcards in SAN are honoured by -like), or a short
    # name entered for a server whose FQDN is in the SAN (e.g. "rds01" vs "rds01.contoso.com").
    $bNameMatch = $false
    foreach ($sName in $aDNS) {
        if (($ServerName -like $sName) -or ($sName -like "$ServerName.*")) {
            $bNameMatch = $true
            break
        }
    }
    if (-not $bNameMatch) {
        Write-Host "Warning: '$ServerName' is not listed in the certificate SAN. Clients may show a name mismatch warning." -ForegroundColor Yellow
    }
    if ($CheckServerAuthentication) {
        foreach ($oExt in $oNewCert.Extensions) {
            if (($oExt -is [System.Security.Cryptography.X509Certificates.X509EnhancedKeyUsageExtension]) -and
                (@($oExt.EnhancedKeyUsages | ForEach-Object { $_.Value }) -notcontains "1.3.6.1.5.5.7.3.1")) {
                Write-Host "Warning: the certificate does not have the 'Server Authentication' usage (1.3.6.1.5.5.7.3.1)." -ForegroundColor Yellow
            }
            if (($oExt -is [System.Security.Cryptography.X509Certificates.X509KeyUsageExtension]) -and
                ($oNewCert.PublicKey.Oid.Value -eq "1.2.840.113549.1.1.1") -and
                -not ($oExt.KeyUsages -band [System.Security.Cryptography.X509Certificates.X509KeyUsageFlags]::KeyEncipherment)) {
                Write-Host "Warning: the RSA key usage does not include 'Key Encipherment'." -ForegroundColor Yellow
            }
        }
    }
    Write-Host ""
}
