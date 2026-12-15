function Get-CertificateFileInFolder {
    # Certificate files of a folder (PEM, DER, P7B, PFX...), optionally with its subfolders
    Param(
        [Parameter(Mandatory)]
        [string]$Path,
        [switch]$Recurse
    )
    $aExtensions = @(".cer", ".crt", ".pem", ".der", ".p7b", ".p7c", ".pfx", ".p12", ".p15")
    Get-ChildItem -LiteralPath $Path -File -Recurse:$Recurse -ErrorAction SilentlyContinue |
        Where-Object { $aExtensions -contains $_.Extension.ToLower() }
}
