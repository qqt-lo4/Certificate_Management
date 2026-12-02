function Invoke-IssueCSR_CLI {
    Param(
        [string]$CertFolder,
        [string]$RequestID,
        [string]$PKIServer,
        [string]$CAName
    )
    $sCertFolder = if ($CertFolder) {
        $CertFolder
    } else {
        Select-CertFolder -Message "Which certificate do you want to issue?" -AllowBack
    }
    if ($sCertFolder.PSTypeNames -and $sCertFolder.PSTypeNames[0] -like "DialogResult.Action.*") { return }
    $sRequestID, $sPKIServer, $sCAName = if ($RequestID -and $PKIServer -and $CAName) {
        $RequestID, $PKIServer, $CAName
    } else {
        $oCertInfo = Get-CertInfo -CertFolder $sCertFolder
        if ($oCertInfo -and $oCertInfo.CSRSubmitted -and $oCertInfo.MoreInfo) {
            $oCertInfo.CSRSubmitted.RequestID, $oCertInfo.MoreInfo.PKIServer, $oCertInfo.MoreInfo.CAName
        } else {
            $hMissingInfo = Read-MissingJsonInfo
            $hMissingInfo."Request ID"
            $hMissingInfo."PKI server name"
            $hMissingInfo."CA Name"
        }
    }
    if (Connect-PKIServer -PKIServer $sPKIServer) {
        $oResult = Sign-CSR -Session $Global:PKISession -RequestID $sRequestID -CAName $sCAName
        if ($oResult.Success) {
            Write-Host "Certificate issued successfully."
        } else {
            Write-Host "Certificate issue failed."
            Write-Host "Reason:"
            Write-host $oResult.Output
        }
        return $oResult
    } else {
        Write-Error "Can't connect to PKI server"
    }
}
