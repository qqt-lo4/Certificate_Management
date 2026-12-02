function Show-NameshieldCertificates_CLI {
    # Lists the certificates of a Nameshield account, then shows the selected one with the usual viewer
    $oSession = Get-NameshieldSession_CLI
    if (-not $oSession) { return }
    try {
        $aCertificates = @(Get-NameshieldCertificateResource -Session $oSession -Resource certificates)
    } catch {
        Write-Host "Could not list the Nameshield certificates: $_" -ForegroundColor Red
        return
    }
    while ($true) {
        $oSelection = Select-CLIDialogObjectInArray -Objects $aCertificates `
            -SelectedColumns @(
                @{ l = 'Id'; e = { $_.id } }
                @{ l = 'Common name'; e = { $_.attributes.common_name } }
                @{ l = 'Status'; e = { $_.attributes.status } }
                @{ l = 'Expires'; e = { $_.attributes.validity_end } }
                @{ l = 'Details'; e = { (@($_.attributes.PSObject.Properties | Where-Object { $_.Name -notin @('common_name', 'status', 'validity_end') -and $_.Value -is [string] -and $_.Value } | ForEach-Object { $_.Value }) | Select-Object -First 4) -join ' | ' }; AutoWidth = $true }
            ) -SelectHeaderMessage "Nameshield $($oSession.Environment) certificates: select one to view it" `
            -OtherMenuItems @(
                New-CLIDialogButton -Text '&Back' -Back
                New-CLIDialogButton -Text '&Exit' -Exit
            ) -EmptyArrayMessage "No certificate in Nameshield $($oSession.Environment)" -ItemsPerPage 15 -Space:$false -HeaderTextInSeparator
        if (Test-DialogAction $oSelection -Action 'Exit') { return $oSelection }
        if (Test-DialogAction $oSelection) { return }
        $oSelected = $oSelection.Value

        Write-Host ''
        Write-Host "------------------- Nameshield certificate $($oSelected.id) -------------------" -ForegroundColor Blue
        $hAttributes = [ordered]@{}
        foreach ($oProperty in $oSelected.attributes.PSObject.Properties) {
            $oValue = if ($oProperty.Value -is [string] -or $oProperty.Value -is [ValueType]) { $oProperty.Value } else { $oProperty.Value | ConvertTo-Json -Depth 5 -Compress }
            $hAttributes[$oProperty.Name] = $oValue
        }
        [pscustomobject]$hAttributes | Format-ListCustom -IgnoreEmptyProperties -PropertiesColor Green

        $sTempFile = $null
        try {
            $oDetails = Get-NameshieldCertificateResource -Session $oSession -Resource certificates -Id $oSelected.id -Fields @{ certificate = 'x509' }
            if (-not $oDetails.attributes.x509) {
                Write-Host 'Nameshield returned no X.509 certificate for this entry.' -ForegroundColor Yellow
                Write-Host ''
                continue
            }
            $sTempFile = Join-Path ([System.IO.Path]::GetTempPath()) ("nameshield_{0}.cer" -f ([string]$oSelected.id -replace '[^A-Za-z0-9_-]', '_'))
            [System.IO.File]::WriteAllText($sTempFile, (ConvertTo-PemCertificate -Text $oDetails.attributes.x509))
            $oViewResult = Show-CertificateSource_CLI -Source $sTempFile -OpenSSLPath $OpenSSLPath
            if (Test-DialogAction $oViewResult -Action 'Exit') { return $oViewResult }
        } catch {
            Write-Host "Could not read the certificate: $_" -ForegroundColor Red
            Write-Host ''
        } finally {
            if ($sTempFile) { Remove-Item -LiteralPath $sTempFile -Force -ErrorAction SilentlyContinue }
        }
    }
}
