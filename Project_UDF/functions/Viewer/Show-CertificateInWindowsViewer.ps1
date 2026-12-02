function Show-CertificateInWindowsViewer {
    # Opens the certificate in the Windows certificate dialog and waits until it is closed
    Param(
        [Parameter(Mandatory)]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$Certificate
    )
    $sTempFile = Join-Path ([System.IO.Path]::GetTempPath()) ($Certificate.Thumbprint + ".cer")
    [System.IO.File]::WriteAllBytes($sTempFile, $Certificate.RawData)
    Write-Host "Close the certificate window to continue..." -ForegroundColor Cyan
    try {
        # No quotes around the path: CryptExtOpenCER takes the rest of the command line as the
        # file name, quotes included (Windows registers it as "CryptExtOpenCER %1")
        Start-Process -FilePath "rundll32.exe" -ArgumentList "cryptext.dll,CryptExtOpenCER $sTempFile" -Wait
    } finally {
        Remove-Item -LiteralPath $sTempFile -Force -ErrorAction SilentlyContinue
    }
}
