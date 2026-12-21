function Show-CLIDialogGeneratedFile {
    <#
    .SYNOPSIS
        Offers actions for a generated file. The default button is focused, not executed.
    .EXAMPLE
        Show-CLIDialogGeneratedFile -Path 'C:\Exports\report.csv' -Label 'Report' -DefaultOpenFolder
    #>
    [CmdletBinding(DefaultParameterSetName = "OpenFile")]
    Param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Path,
        [string]$Label = "File",
        [Parameter(ParameterSetName = "OpenFile")]
        [switch]$DefaultOpenFile,
        [Parameter(ParameterSetName = "OpenFolder")]
        [switch]$DefaultOpenFolder,
        [Parameter(ParameterSetName = "CopyPath")]
        [switch]$DefaultCopyPath,
        [Parameter(ParameterSetName = "Back")]
        [switch]$DefaultBack
    )
    $iFocusedRow = if ($DefaultOpenFolder) { 1 } elseif ($DefaultCopyPath) { 2 } elseif ($DefaultBack) { 3 } else { 0 }
    $oDialog = New-CLIDialog -FocusedRow $iFocusedRow -Rows @(
        New-CLIDialogSeparator -Text "$Label generated successfully" -AutoLength
        New-CLIDialogProperty -Header "$Label path" -Text $Path
        New-CLIDialogSeparator -AutoLength
        New-CLIDialogButton -Text "&Open the file" -Object {
            Invoke-Item -LiteralPath $Path -ErrorAction Stop
            Write-Host "File opened." -ForegroundColor Green
            Invoke-Pause
        } -AddNewLine
        New-CLIDialogButton -Text "Open &folder containing the file" -Object {
            Start-Process -FilePath explorer.exe -ArgumentList "/select,`"$Path`"" -ErrorAction Stop
            Write-Host "Folder opened." -ForegroundColor Green
            Invoke-Pause
        } -AddNewLine
        New-CLIDialogButton -Text "&Copy the file path" -Object {
            Set-Clipboard -Value $Path -ErrorAction Stop
            Write-Host "Path copied to the clipboard." -ForegroundColor Green
            Invoke-Pause
        } -AddNewLine
        New-CLIDialogSeparator -AutoLength
        New-CLIDialogButton -Text "&Back" -Back -Object { return $null } -AddNewLine
        New-CLIDialogSeparator -AutoLength
    )
    Invoke-CLIDialog -InputObject $oDialog
}
