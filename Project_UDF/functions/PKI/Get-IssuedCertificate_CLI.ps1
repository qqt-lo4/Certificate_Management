function Get-IssuedCertificate_CLI {
    Param(
        [string]$CertFolder,
        [string]$RequestID,
        [string]$PKIServer,
        [string]$CAName
    )
    $sCertFolder = if ($CertFolder) {
        $CertFolder
    } else {
        Select-CertFolder -Message "Which certificate do you want to retreive from PKI server?" -AllowBack
    }
    if ($sCertFolder.PSTypeNames -and $sCertFolder.PSTypeNames[0] -like "DialogResult.Action.*") { return }
    $oCertInfo = Get-CertInfo -CertFolder $sCertFolder
    $sRequestID, $sPKIServer, $sCAName = if ($RequestID -and $PKIServer -and $CAName) {
        $RequestID, $PKIServer, $CAName
    } elseif ($oCertInfo -and $oCertInfo.CSRSubmitted -and $oCertInfo.MoreInfo) {
        $oCertInfo.CSRSubmitted.RequestID, $oCertInfo.MoreInfo.PKIServer, $oCertInfo.MoreInfo.CAName
    } else {
        $hMissingInfo = Read-MissingJsonInfo
        $hMissingInfo."Request ID"
        $hMissingInfo."PKI server name"
        $hMissingInfo."CA Name"
    }
    # File base name must be file-system safe: prefer the stored SafeName, fall back to a
    # sanitized FriendlyName (older CertInfo), then to the folder-derived name.
    $sCertName = if ($oCertInfo -and $oCertInfo.MoreInfo.SafeName) {
        $oCertInfo.MoreInfo.SafeName
    } elseif ($oCertInfo -and $oCertInfo.MoreInfo.FriendlyName) {
        ConvertTo-SafeFileName -Name $oCertInfo.MoreInfo.FriendlyName
    } else {
        $sCertFolderName = $sCertFolder.Substring($sCertFolder.LastIndexOf("\") + 1)
        Get-CertificateNameFromFolder -FolderName $sCertFolderName
    }
    if (Connect-PKIServer -PKIServer $sPKIServer) {
        $sOutCer = $sCertFolder + "\" + $sCertName + ".cer"
        $sOutCertChain = $sCertFolder + "\" + $sCertName + ".p7b"
        #$sPKIWorkFolder = Get-PKICSRFolder -PKIServer $sPKIServer
        #$oResult = Get-IssuedCertificate -Session $Global:PKISession -RequestID $sRequestID -CAName $sCAName -CertOut $sOutCer -CertChainOut $sOutCertChain -PKIWorkFolder $sPKIWorkFolder
        $oResult = Get-IssuedCertificate -Session $Global:PKISession -RequestID $sRequestID -CAName $sCAName -CertOut $sOutCer -CertChainOut $sOutCertChain
        if ($oResult.Success) {
            Write-Host "Certificate retrieved successfully."
            Write-Host "Cert file = $($oResult.Cert)"
            Write-Host "Cert chain file = $($oResult.CertChain)"
        } else {
            Write-Host "Certificate retrieve failed."
            Write-Host "Reason:"
            Write-host $oResult.Output
        }
        return $oResult
    } else {
        Write-Error "Can't connect to PKI server"
    }
}
