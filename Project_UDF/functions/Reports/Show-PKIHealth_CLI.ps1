function Show-PKIHealth_CLI {
    try {
        $aFindings = @(Test-PKIHealth -ErrorAction Stop)
    } catch {
        Write-Warning "Could not run the PKI health report: $_"
        return
    }
    if ($aFindings.Count -eq 0) {
        Write-Host 'The PKI health report returned no checks.' -ForegroundColor Yellow
        return
    }
    $hStatusPriority = @{ Critical = 0; Warning = 1; Healthy = 2; NotApplicable = 3 }
    $aFindings = @($aFindings | Sort-Object `
        @{ Expression = { if ($hStatusPriority.ContainsKey($_.Status)) { $hStatusPriority[$_.Status] } else { 4 } } }, `
        Authority, Check)

    $oOverallFinding = $aFindings | Where-Object Check -eq 'Overall status' | Select-Object -First 1
    $aFindings = @($aFindings | Where-Object Check -ne 'Overall status')
    $aCritical = @($aFindings | Where-Object Status -eq 'Critical').Count
    $aWarnings = @($aFindings | Where-Object Status -eq 'Warning').Count
    $sOverallStatus = if ($oOverallFinding) { $oOverallFinding.Status } elseif ($aCritical) { 'Critical' } elseif ($aWarnings) { 'Warning' } else { 'Healthy' }
    Write-Host ("PKI health: {0}; {1} critical, {2} warning finding(s)." -f $sOverallStatus, $aCritical, $aWarnings) `
        -ForegroundColor $(switch ($sOverallStatus) { 'Critical' { 'Red' } 'Warning' { 'Yellow' } default { 'Green' } })

    while ($true) {
        $oSelection = Select-CLIDialogObjectInArray -Objects $aFindings `
            -SelectedColumns @(
                @{ n = 'Status'; e = { $_.Status }; CellColor = {
                    param($Value, $Row)
                    switch ($Value) {
                        'Healthy' { [System.ConsoleColor]::Green }
                        'Warning' { [System.ConsoleColor]::Yellow }
                        'Critical' { [System.ConsoleColor]::Red }
                    }
                } }
                'Authority', 'Check',
                @{ n = 'NextUpdate'; e = { if ($null -ne $_.NextUpdate) { $_.NextUpdate.ToLocalTime() } } },
                @{ n = 'Details'; e = { $_.Details }; AutoWidth = $true }
            ) `
            -SelectHeaderMessage 'PKI health findings (the report is not recalculated when returning)' `
            -OtherMenuItems @(
                New-CLIDialogButton -Text '&Export CSV' -Other -Object { 'ExportReport' }
                New-CLIDialogButton -Text '&Exit' -Exit
            ) -ItemsPerPage 12 -Space:$false -AllowBack -HeaderTextInSeparator

        if (Test-DialogAction $oSelection -Action 'Exit') { return $oSelection }
        if ($oSelection.PSTypeNames -and $oSelection.PSTypeNames[0] -eq 'DialogResult.Action.Other') {
            if ($oSelection.Value -eq 'ExportReport') {
                $sOutputDir = Get-ScriptDir -OutputDir
                New-Item -Path $sOutputDir -ItemType Directory -Force | Out-Null
                $sReportPath = Join-Path $sOutputDir ("PKIHealth_{0}.csv" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
                $aFindings | Select-Object Status, Authority, Check, Details, URL, ThisUpdate, NextUpdate |
                    Export-Csv -Path $sReportPath -NoTypeInformation -Encoding utf8BOM -Delimiter ';'
                Write-Host "Report saved to: $sReportPath" -ForegroundColor Cyan
            }
            continue
        }
        if ($oSelection.PSTypeNames -and $oSelection.PSTypeNames[0] -eq 'DialogResult.Value') {
            Write-Host ''
            $hFinding = [ordered]@{}
            foreach ($sProperty in @('Status', 'Authority', 'Check', 'Details', 'URL', 'ThisUpdate', 'NextPublish', 'NextUpdate')) {
                $oValue = $oSelection.Value.$sProperty
                if ($sProperty -in @('ThisUpdate', 'NextPublish', 'NextUpdate') -and $null -ne $oValue) {
                    $oValue = $oValue.ToLocalTime()
                }
                $hFinding[$sProperty] = $oValue
            }
            [pscustomobject]$hFinding | Format-ListCustom -IgnoreEmptyProperties -PropertiesColor Green
            Write-Host ''
            continue
        }
        return
    }
}
