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

    $sReportFile = $sReportPath
    $Menu = New-Menu -Text "Report saved: $sReportPath" -Content @(
        New-MenuItem -Text "&Open the file" -Content { Invoke-Item -LiteralPath $sReportFile }.GetNewClosure()
        New-MenuItem -Text "Open the &folder containing the file" -Content { Start-Process -FilePath explorer.exe -ArgumentList "/select,`"$sReportFile`"" }.GetNewClosure()
        New-MenuItem -Text "&Copy the file path" -Content { Set-Clipboard -Value $sReportFile }.GetNewClosure()
    ) -OtherMenuItems (New-MenuAction -Text "&Back" -Back) -SeparatorColor Blue
    Invoke-Menu -Menu $Menu
}