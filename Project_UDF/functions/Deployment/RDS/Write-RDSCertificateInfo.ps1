function Write-RDSCertificateInfo {
    Param(
        [Parameter(Mandatory)]
        [object]$RDSCertInfo,
        [string]$Title = "Current RDS certificates"
    )
    Write-Host ""
    Write-Host ("---- {0} on {1} ({2} mode) ----" -f $Title, $RDSCertInfo.ComputerName, $RDSCertInfo.DeploymentMode) -ForegroundColor Blue
    $RDSCertInfo.Certificates |
        Select-Object Role, Level, Subject, @{ l = "Expires"; e = { $_.NotAfter } }, Thumbprint |
        Format-Table -AutoSize | Out-String | Write-Host
}
