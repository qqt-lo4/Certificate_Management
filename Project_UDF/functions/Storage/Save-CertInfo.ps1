function Save-CertInfo {
    Param(
        [Parameter(Mandatory)]
        [string]$CertFolder,
        [Parameter(Mandatory)]
        [object]$CertInfo,
        [string]$CertInfoFileName = "CertInfo.json"
    )
    $CertInfo | ConvertTo-Json -Depth 10 | Out-File ($CertFolder + "\" + $CertInfoFileName)
}