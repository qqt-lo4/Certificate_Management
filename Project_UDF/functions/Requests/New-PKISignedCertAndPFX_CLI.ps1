function New-PKISignedCertAndPFX_CLI {
    Param(
        [string]$OpenSSLPath,
        [switch]$ItemsMode,
        [hashtable]$InitialValues,
        [hashtable]$PrebuiltCSR,
        [switch]$ForWindowsStore
    )
    # Returns the New-PFX_CLI result (PfxPath, Password, Folder) on success, nothing on failure
    $oCSR = New-CSR_CLI -OpenSSLPath $OpenSSLPath -ItemsMode:$ItemsMode -InitialValues $InitialValues -PrebuiltCSR $PrebuiltCSR
    if ($oCSR.PSObject.TypeNames[0] -eq "DialogResult.Action.Back") {
        return $oCSR
    }
    $Global:oCSR = $oCSR
    Write-Host "-------------------------- Send-CSRToCA -------------------------" -ForegroundColor Blue
    $oSubmittedCSR = Send-CSRToCA_CLI -CertFolder $oCSR.Folder -CSRConfig $oCSR.CSR -CSRMoreInfo $oCSR.MoreInfo
    $Global:oSubmittedCSR = $oSubmittedCSR
    if ($oSubmittedCSR.Result.Success) {
        if ($oSubmittedCSR.Result.Disposition -eq 3) {
            Write-Host 'The CA issued this certificate during submission; resubmission is not required.' -ForegroundColor Green
            $oIssuedCertInfo = [pscustomobject]@{ Success = $true; AlreadyIssued = $true }
        } else {
            Write-Host "------------------------ Invoke-IssueCSR ------------------------" -ForegroundColor Blue
            $oIssuedCertInfo = Invoke-IssueCSR_CLI -CertFolder $oCSR.Folder -RequestID $oSubmittedCSR.Result.RequestID -PKIServer $oSubmittedCSR.PKIServer -CAName $oSubmittedCSR.CAName
        }
        $Global:oIssuedCertInfo = $oIssuedCertInfo
        if (-not $oIssuedCertInfo.Success) {
            Write-Host 'Checking whether the CA issued the certificate before the resubmit failed...' -ForegroundColor Yellow
        }

        Write-Host "--------------------- Get-IssuedCertificate ---------------------" -ForegroundColor Blue
        $oRetrievedCertInfo = Get-IssuedCertificate_CLI -CertFolder $oCSR.Folder -RequestID $oSubmittedCSR.Result.RequestID -PKIServer $oSubmittedCSR.PKIServer -CAName $oSubmittedCSR.CAName
        $Global:oRetrievedCertInfo = $oRetrievedCertInfo
        if ($oRetrievedCertInfo.Success) {
            if (-not $oIssuedCertInfo.Success) {
                Write-Host 'The certificate was already issued by the CA; continuing with the retrieved certificate.' -ForegroundColor Green
            }
            Write-Host "-------------------------- New-PFX_CLI --------------------------" -ForegroundColor Blue
            $oPfx = New-PFX_CLI -OpenSSLPath $OpenSSLPath -PrivateKeyPassword $oCSR.CSR.KeyPassword -CertFolder $oCSR.Folder -ForWindowsStore:$ForWindowsStore
            Write-Host "-----------------------------------------------------------------" -ForegroundColor Blue
            return $oPfx
        } else {
            if (-not $oIssuedCertInfo.Success) {
                Write-Host "Certificate issue/resubmit failed." -ForegroundColor Red
                Write-Host "Reason:"
                Write-Host $oIssuedCertInfo.Output
            }
            Write-Host "Failed to get issued certificate" -ForegroundColor Red
            Write-Host "Reason:"
            Write-Host $oRetrievedCertInfo.Output
        }
    } else {
        Write-Host "CSR submission failed" -ForegroundColor Red
        Write-Host "Reason:"
        Write-Host $oSubmittedCSR.Result.Output
    }
}
