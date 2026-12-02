function Invoke-ImportCertFlow_CLI {
    Param(
        [string]$OpenSSLPath
    )
    while ($true) {
        $oImported = Import-CertToFormValues
        if ($null -eq $oImported) { return }
        if ($oImported.PSTypeNames -and $oImported.PSTypeNames[0] -like "DialogResult.Action.*") { return }
        $oResult = New-PKISignedCertAndPFX_CLI -OpenSSLPath $OpenSSLPath -ItemsMode -InitialValues $oImported
        if (-not ($oResult -and $oResult.PSTypeNames -and $oResult.PSTypeNames[0] -eq "DialogResult.Action.Back")) {
            return
        }
    }
}
