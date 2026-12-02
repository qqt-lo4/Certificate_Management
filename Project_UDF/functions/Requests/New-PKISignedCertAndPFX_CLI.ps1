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
        Write-Host "------------------------ Invoke-IssueCSR ------------------------" -ForegroundColor Blue
        $oIssuedCertInfo = Invoke-IssueCSR_CLI -CertFolder $oCSR.Folder -RequestID $oSubmittedCSR.Result.RequestID -PKIServer $oSubmittedCSR.PKIServer -CAName $oSubmittedCSR.CAName
        $Global:oIssuedCertInfo = $oIssuedCertInfo
        if ($oIssuedCertInfo.Success) {
            Write-Host "--------------------- Get-IssuedCertificate ---------------------" -ForegroundColor Blue
            $oRetrievedCertInfo = Get-IssuedCertificate_CLI -CertFolder $oCSR.Folder -RequestID $oSubmittedCSR.Result.RequestID -PKIServer $oSubmittedCSR.PKIServer -CAName $oSubmittedCSR.CAName
            $Global:oRetrievedCertInfo = $oRetrievedCertInfo
            if ($oRetrievedCertInfo.Success) {
                Write-Host "-------------------------- New-PFX_CLI --------------------------" -ForegroundColor Blue
                $oPfx = New-PFX_CLI -OpenSSLPath $OpenSSLPath -PrivateKeyPassword $oCSR.CSR.KeyPassword -CertFolder $oCSR.Folder -ForWindowsStore:$ForWindowsStore
                Write-Host "-----------------------------------------------------------------" -ForegroundColor Blue
                return $oPfx
            } else {
                Write-Host "Failed to get issued certificate" -ForegroundColor Red
                Write-Host "Reason:"
                Write-Host $oRetrievedCertInfo.Output
            }
        } else {
            Write-Host "Failed to issue certificate" -ForegroundColor Red
            Write-Host "Reason:"
            Write-Host $oSubmittedCSR.Output
        }
    } else {
        Write-Host "CSR submission failed" -ForegroundColor Red
        Write-Host "Reason:"
        Write-Host $oSubmittedCSR.Result.Output
    }
}
