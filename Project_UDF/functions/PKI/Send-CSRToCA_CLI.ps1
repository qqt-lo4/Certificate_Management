function Send-CSRToCA_CLI {
    Param(
        [string]$CertFolder,
        [object]$CSRConfig,
        [object]$CSRMoreInfo
    )
    $sCertFolder = if ($CertFolder) {
        $CertFolder
    } else {
        Select-CertFolder -Message "Which CSR do you want to send to CA?" -AllowBack
    }
    if ($sCertFolder.PSTypeNames -and $sCertFolder.PSTypeNames[0] -like "DialogResult.Action.*") { return }
    $oCertInfo = if ($CSRConfig -and $CSRMoreInfo) { $null } else { Get-CertInfo -CertFolder $sCertFolder }
    $hCSRConfig = if ($CSRConfig) { $CSRConfig } elseif ($oCertInfo) { $oCertInfo.CSR } else { $null }
    $hCSRMoreInfo = if ($CSRMoreInfo) { $CSRMoreInfo } elseif ($oCertInfo) { $oCertInfo.MoreInfo } else { $null }
    #$sPKICSRFolder = Get-PKICSRFolder -PKIServer $hCSRMoreInfo.PKIServer
    $hSubmitCSR = @{
        #CSRPath = ($sPKICSRFolder + (Split-Path $hCSRConfig.CSROutPath -Leaf))
        CSRContent = Get-Content -Path $hCSRConfig.CSROutPath -Raw
        #PKIServer = $hCSRMoreInfo.PKIServer
        CAName = $hCSRMoreInfo.CAName
    }
    if (Connect-PKIServer -PKIServer $hCSRMoreInfo.PKIServer -Verbose) {
        #Copy-Item -Path $hCSRConfig.CSROutPath -Destination $sPKICSRFolder -ToSession $Global:PKISession
        $oResult = Send-CSRToCA @hSubmitCSR -Session $Global:PKISession
        if ($oResult.Success) {
            Write-Host "CSR sent successfully!"
            Write-Host "RequestID: $($oResult.RequestID)"
        } else {
            Write-Host "Failed to submit CSR"
            Write-Host "Reason:"
            Write-Host $oResult.Output
        }
        $oCertInfoToSave = if ($oCertInfo) { $oCertInfo } else { @{ CSR = $hCSRConfig; MoreInfo = $hCSRMoreInfo } }
        $oCertInfoToSave | Add-Member -NotePropertyName "CSRSubmitted" -NotePropertyValue $oResult -Force
        Save-CertInfo -CertFolder $sCertFolder -CertInfo $oCertInfoToSave
        $hSubmitCSR.Result = $oResult
        return $hSubmitCSR
    } else {
        Write-Error "Can't connect to PKI server"
    }
}
