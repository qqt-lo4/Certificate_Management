function Select-NameshieldResourceId_CLI {
    # Returns the selected resource Id, '' for None, or a dialog action
    Param(
        [object[]]$Resources,
        [Parameter(Mandatory)]
        [string]$Header
    )
    $oSelection = Select-CLIDialogObjectInArray -Objects @($Resources) `
        -SelectedColumns @(
            @{ l = 'Id'; e = { $_.id } }
            @{ l = 'Details'; e = { (@($_.attributes.PSObject.Properties | Where-Object { $_.Value -is [string] -and $_.Value } | ForEach-Object { $_.Value }) | Select-Object -First 5) -join ' | ' }; AutoWidth = $true }
        ) -SelectHeaderMessage $Header `
        -OtherMenuItems @(
            New-CLIDialogButton -Other -Text '&None' -Object { 'None' }
            New-CLIDialogButton -Text '&Back' -Back
            New-CLIDialogButton -Text '&Exit' -Exit
        ) -EmptyArrayMessage 'None available' -FooterMessage '' -SeparatorColor Blue -HeaderTextInSeparator -DontShowPageNumberWhenOnlyOnePage
    if (Test-DialogAction $oSelection -Action 'Other') { return '' }
    if (Test-DialogAction $oSelection) { return $oSelection }
    return [string]$oSelection.Value.id
}
