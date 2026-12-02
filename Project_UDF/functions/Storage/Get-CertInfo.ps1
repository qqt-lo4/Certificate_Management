function Get-CertInfo {
    Param(
        [Parameter(Mandatory)]
        [string]$CertFolder,
        [string]$CertInfoFileName = "CertInfo.json"
    )
    $sPath = $CertFolder + "\" + $CertInfoFileName
    if ((Test-Path $sPath -PathType Leaf) -and ((Get-Item $sPath).Length -gt 0)) {
        return Get-Content $sPath | ConvertFrom-Json
    }
    return $null
}