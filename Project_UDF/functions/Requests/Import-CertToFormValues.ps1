function Import-CertToFormValues {
    $oDialogResult = Read-CLIDialogValidatedValue `
        -Header "Enter a certificate file path, an HTTPS or RDP URL, a host[:port], or a SQL Server instance (server\instance) to import" `
        -PropertyName "Path / URL / Host" `
        -ValidationMethod { param($v) return ($v.Trim().Length -gt 0) } `
        -ErrorMessage "Value cannot be empty" `
        -AllowCancel

    if ($null -eq $oDialogResult) { return $null }
    if ($oDialogResult.PSTypeNames -and $oDialogResult.PSTypeNames[0] -like "DialogResult.Action.*") {
        return $oDialogResult
    }
    $sInput = if ($oDialogResult.PSTypeNames -and $oDialogResult.PSTypeNames[0] -eq "DialogResult.Value") {
        $oDialogResult.Value
    } else {
        [string]$oDialogResult
    }
    $oCert = $null
    try {
        # A file can hold several certificates (P7B, PEM bundle): keep the leaf
        $oCert = Get-SortedCertificateChain -Certificates @(Get-CertificateFromInput -InputString $sInput) | Select-Object -First 1
    } catch {
        Write-Host "Failed to load certificate: $_" -ForegroundColor Red
        return $null
    }
    if (-not $oCert) { return $null }

    Write-Host "Imported certificate subject: $($oCert.Subject)" -ForegroundColor Green

    return ConvertTo-CertFormValues -Certificate $oCert
}
