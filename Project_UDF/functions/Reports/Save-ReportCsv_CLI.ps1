function Save-ReportCsv_CLI {
    # Writes a report to a CSV file (UTF-8 with BOM for Excel) in the output directory, then shows a
    # menu to open the file, open its folder or copy its path, until the user goes back to the report.
    Param(
        [Parameter(Mandatory)]
        [object[]]$InputObject,
        [Parameter(Mandatory)]
        [string[]]$Properties,
        [Parameter(Mandatory)]
        [string]$FilePrefix
    )
    $sOutputDir = Get-ScriptDir -OutputDir
    New-Item -Path $sOutputDir -ItemType Directory -Force | Out-Null
    $sReportPath = Join-Path $sOutputDir ("{0}_{1}.csv" -f $FilePrefix, (Get-Date -Format 'yyyyMMdd-HHmmss'))
    try {
        $InputObject | Select-Object $Properties |
            Export-Csv -Path $sReportPath -NoTypeInformation -Encoding utf8BOM -Delimiter ';' -ErrorAction Stop
    } catch {
        Write-Warning "Could not save the report: $_"
        return
    }

    Invoke-CLIDialog -InputObject @(
        New-CLIDialogSeparator -Text "Report generated successfully" -AutoLength
        New-CLIDialogProperty -Header "Report path" -Text $sReportPath
        New-CLIDialogSeparator -AutoLength
        New-CLIDialogButton -Text "&Open the file" -Object { 
            Invoke-Item -LiteralPath $sReportPath
            Write-Host "File opened." -ForegroundColor Green
            Invoke-Pause 
        } -AddNewLine
        New-CLIDialogButton -Text "Open &folder containing the file" -Object { 
            Start-Process -FilePath explorer.exe -ArgumentList "/select,`"$sReportPath`""
            Write-Host "Folder opened." -ForegroundColor Green
            Invoke-Pause 
        } -AddNewLine
        New-CLIDialogButton -Text "&Copy the file path" -Object { 
            Set-Clipboard -Value $sReportPath
            Write-Host "Path copied to the clipboard." -ForegroundColor Green
            Invoke-Pause 
        } -AddNewLine
        New-CLIDialogSeparator -AutoLength
        New-CLIDialogButton -Text "&Back" -Back -Object { return $null } -AddNewLine
        New-CLIDialogSeparator -AutoLength
    )
}