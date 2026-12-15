$sSshModule = Join-Path (Split-Path $PSScriptRoot) 'PSSomeSshThings\PSSomeSshThings.psd1'
if (-not (Get-Command New-SshShell -ErrorAction SilentlyContinue)) {
    if (Test-Path -LiteralPath $sSshModule) { Import-Module $sSshModule -ErrorAction Stop }
    else { Import-Module PSSomeSshThings -ErrorAction Stop }
}
$sCertificatesModule = Join-Path (Split-Path $PSScriptRoot) 'PSSomeCertificatesThings\PSSomeCertificatesThings.psd1'
if (-not (Get-Command New-DerElement -ErrorAction SilentlyContinue)) {
    if (Test-Path -LiteralPath $sCertificatesModule) { Import-Module $sCertificatesModule -Global -ErrorAction Stop -WarningAction SilentlyContinue }
    else { Import-Module PSSomeCertificatesThings -Global -ErrorAction Stop -WarningAction SilentlyContinue }
}
foreach ($Script in (Get-ChildItem -Path (Join-Path $PSScriptRoot 'functions') -Filter '*.ps1' -File -Recurse)) {
    . $Script.FullName
}