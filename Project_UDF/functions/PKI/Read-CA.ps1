function Read-CA {
    Param(
        [string]$CANameFilter,
        [string]$DefaultCAName
    )
    $sCANameFilter = if ($CANameFilter) {
        $CANameFilter
    } else {
        if ($ScriptConfig.CAFilter -and ($ScriptConfig.CAFilter -ne "")) {
            $ScriptConfig.CAFilter
        }
    }
    $aCA = if ($sCANameFilter) { Get-CA -Filter $sCANameFilter } else { Get-CA }
    $aMoreButtons = @(
        New-CLIDialogButton -Other -Text "Do not include a template name" -Object { return "" }
        New-CLIDialogButton -Text "&Back" -Back
    )
    # was Select-CLIObjectInArray
    $hSelectParams = @{
        Objects = $aCA
        SelectHeaderMessage = "Please select the CA"
        SelectedColumns = @{ l = "CA Name" ; e = { $_.Name } }
        OtherMenuItems = $aMoreButtons
        DontShowPageNumberWhenOnlyOnePage = $true
        FooterMessage = ""
        SeparatorColor = [System.ConsoleColor]::Blue
        Space = $true
        HeaderTextInSeparator = $true
    }
    if ($DefaultCAName) {
        $hSelectParams.SelectedObjects = @($DefaultCAName)
        $hSelectParams.SelectedObjectsUniqueProperty = "Name"
    }
    $oResult = Select-CLIDialogObjectInArray @hSelectParams
    if ($oResult.PSTypeNames -and $oResult.PSTypeNames[0] -eq "DialogResult.Action.Back") {
        return New-DialogResultAction -Action "Back"
    }
    return $oResult.Value
}
