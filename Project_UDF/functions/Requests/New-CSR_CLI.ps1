function New-CSR_CLI {
    Param(
        [string]$OpenSSLPath,
        [switch]$ItemsMode,
        [hashtable]$InitialValues,
        [hashtable]$PrebuiltCSR   # @{ CSR; MoreInfo } already built (same shape as Read-CSR): no wizard
    )
    $oCSR = if ($PrebuiltCSR) { $PrebuiltCSR } else { Read-CSR -ItemsMode:$ItemsMode -InitialValues $InitialValues }
    if ($oCSR.PSObject.TypeNames[0] -eq "DialogResult.Action.Back") {
        return $oCSR
    }
    $hCSR = $oCSR.CSR
    $hMoreInfo = $oCSR.MoreInfo
    $hMoreInfo.Add("FolderName", $hCSR.FolderName)
    $hMoreInfo.Add("FriendlyName", $hCSR.FriendlyName)
    $hMoreInfo.Add("SafeName", $hCSR.SafeName)
    $hCSR.Remove("FolderName")
    $hCSR.Remove("FriendlyName")
    $hCSR.Remove("SafeName")
    $sWorkingDir = (Get-ScriptDir -WorkingDir)
    $sCertFolder = $sWorkingDir + "\" + $hMoreInfo.FolderName
    Save-CertInfo -CertFolder $sCertFolder -CertInfo @{ CSR = $hCSR; MoreInfo = $hMoreInfo }
    New-OpenSSLCSR @hCSR -OpenSSLPath $OpenSSLPath | Out-String | Write-Host
    $oResult = [pscustomobject]@{
        CSR = $hCSR
        MoreInfo = $hMoreInfo
        Folder = $sWorkingDir + "\" + $hMoreInfo.FolderName
    }
    return $oResult
}
