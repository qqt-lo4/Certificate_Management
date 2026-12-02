function ConvertTo-PemCertificate {
    Param([string]$Text)
    if ($Text -match '-----BEGIN CERTIFICATE-----') { return $Text.Trim() + "`n" }
    $sBase64 = $Text -replace '\s', ''
    return "-----BEGIN CERTIFICATE-----`n" + (($sBase64 -split '(.{64})' | Where-Object { $_ }) -join "`n") + "`n-----END CERTIFICATE-----`n"
}
