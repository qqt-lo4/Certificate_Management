function Show-CertificateOpenSSLText {
    # Displays the full decoding of the certificate made by OpenSSL (all extensions, raw values)
    Param(
        [Parameter(Mandatory)]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$Certificate,
        [Parameter(Mandatory)]
        [string]$OpenSSLPath
    )
    $sTempFile = Join-Path ([System.IO.Path]::GetTempPath()) ($Certificate.Thumbprint + ".der")
    [System.IO.File]::WriteAllBytes($sTempFile, $Certificate.RawData)
    try {
        & $OpenSSLPath x509 -inform DER -in $sTempFile -noout -text | Out-Host
    } finally {
        Remove-Item -LiteralPath $sTempFile -Force -ErrorAction SilentlyContinue
    }
    Write-Host ""
}
