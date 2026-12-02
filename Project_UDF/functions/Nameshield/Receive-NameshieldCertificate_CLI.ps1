function Receive-NameshieldCertificate_CLI {
    # Waits for a Nameshield order saved in a working folder, writes the certificate and its chain, then builds the PFX
    Param(
        [string]$CertFolder,
        [securestring]$KeyPassword
    )
    $sCertFolder = if ($CertFolder) { $CertFolder } else { Select-CertFolder -Message 'Which Nameshield order do you want to retrieve?' -AllowBack }
    if (Test-DialogAction $sCertFolder) { return }
    $oCertInfo = Get-CertInfo -CertFolder $sCertFolder
    if (-not ($oCertInfo -and $oCertInfo.NameshieldOrder)) {
        Write-Host 'This folder holds no Nameshield order.' -ForegroundColor Yellow
        Write-Host ''
        return
    }
    $oOrderInfo = $oCertInfo.NameshieldOrder
    $oSession = Get-NameshieldSession_CLI -Environment $oOrderInfo.Environment
    if (-not $oSession) { return }

    Write-Host "Waiting for Nameshield $($oOrderInfo.Environment) order $($oOrderInfo.Id) (checked every 30 seconds, up to 30 minutes)..." -ForegroundColor Cyan
    try {
        $oOrder = Wait-NameshieldCertificateOrder -Session $oSession -OrderId $oOrderInfo.Id -IntervalSeconds 30 -TimeoutMinutes 30 -ErrorAction Stop
    } catch {
        Write-Host "$_" -ForegroundColor Yellow
        Write-Host 'Use "Retrieve an ordered certificate" later to resume.' -ForegroundColor Yellow
        Write-Host ''
        return
    }

    $sCertName = if ($oCertInfo.MoreInfo.SafeName) { $oCertInfo.MoreInfo.SafeName } else { Get-CertificateNameFromFolder -FolderName (Split-Path $sCertFolder -Leaf) }
    $sCerPath = Join-Path $sCertFolder "$sCertName.cer"
    [System.IO.File]::WriteAllText($sCerPath, (ConvertTo-PemCertificate -Text $oOrder.attributes.x509))
    Write-Host "Certificate saved to $sCerPath" -ForegroundColor Green
    if ($oOrder.attributes.cacert_inter) {
        $sChainPath = Join-Path $sCertFolder "$sCertName.chain.crt"
        [System.IO.File]::WriteAllText($sChainPath, (ConvertTo-PemCertificate -Text $oOrder.attributes.cacert_inter))
        Write-Host "Intermediate certificate saved to $sChainPath" -ForegroundColor Green
    }
    if ($oOrder.attributes.cacert_root) {
        $sRootPath = Join-Path $sCertFolder "$sCertName.root.crt"
        [System.IO.File]::WriteAllText($sRootPath, (ConvertTo-PemCertificate -Text $oOrder.attributes.cacert_root))
        Write-Host "Root certificate saved to $sRootPath" -ForegroundColor Green
    }
    $oOrderInfo.Status = $oOrder.attributes.status
    Save-CertInfo -CertFolder $sCertFolder -CertInfo $oCertInfo
    Write-Host ''

    $hPfxParams = @{ OpenSSLPath = $OpenSSLPath; CertFolder = $sCertFolder }
    if ($KeyPassword) { $hPfxParams.PrivateKeyPassword = $KeyPassword }
    $null = New-PFX_CLI @hPfxParams
}
