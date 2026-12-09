function Invoke-YesNoCLIDialog {
    <#
    .SYNOPSIS
        Displays a Yes/No confirmation dialog with optional Cancel button.

    .DESCRIPTION
        This is a convenience function that creates and displays a simple Yes/No/Cancel confirmation
        dialog using the CLI Dialog framework. It provides a quick way to ask the user for confirmation
        with customizable button layouts (horizontal or vertical), button text, keyboard shortcuts,
        colors, and a recommended default option. The function handles all the dialog creation and
        returns the user's choice as a string action ("Yes", "No", or "Cancel").

    .PARAMETER Message
        The question or message to display to the user. This parameter is mandatory.
        Example: "Do you want to continue?", "Delete this file?", "Save changes?"

    .PARAMETER InputObject
        Optional hashtable, ordered dictionary or PSCustomObject displayed as read-only
        properties above the question. Dictionary and property order is preserved;
        array values are displayed on separate lines. All supplied properties are shown.

    .PARAMETER InputObjectHeader
        Optional title in the separator above the object. A second separator is displayed
        below the object, before the question. Used only when InputObject has properties.

    .PARAMETER YNC
        Switch parameter (ParameterSet "YNC", default). Creates a dialog with Yes, No, and Cancel buttons.
        This is the most common configuration for operations that can be confirmed, declined, or aborted.

    .PARAMETER NC
        Switch parameter (ParameterSet "NC"). Creates a dialog with only No and Cancel buttons.
        Useful for "decline or abort" scenarios where there's no affirmative action.

    .PARAMETER YN
        Switch parameter (ParameterSet "YN"). Creates a dialog with only Yes and No buttons.
        Useful for simple binary choices where cancellation is not an option.

    .PARAMETER YesButtonText
        The text to display on the Yes button. Default is "&Yes" (with Y as keyboard shortcut).
        Use "&" to specify the underlined character for keyboard shortcut.

    .PARAMETER YesKeyboard
        The keyboard shortcut for the Yes button. Default is Y key.
        Example: [System.ConsoleKey]::Y, [System.ConsoleKey]::O for OK

    .PARAMETER NoButtonText
        The text to display on the No button. Default is "&No" (with N as keyboard shortcut).

    .PARAMETER NoKeyboard
        The keyboard shortcut for the No button. Default is N key.

    .PARAMETER CancelButtonText
        The text to display on the Cancel button. Default is "&Cancel" (with C as keyboard shortcut).
        Only displayed when using YNC or NC parameter sets.

    .PARAMETER CancelKeyboard
        The keyboard shortcut for the Cancel button. Default is C key.
        Cancel button also responds to Escape key automatically.

    .PARAMETER Vertical
        Switch parameter. When specified, arranges buttons vertically (stacked) instead of
        horizontally (side-by-side). Useful for narrow console windows or many buttons.

    .PARAMETER SpaceBefore
        The number of space characters to display before the buttons. Default is 5.
        Used for indentation and visual alignment.

    .PARAMETER Recommended
        Specifies which button should be focused by default. Valid values: "Yes", "No", "Cancel".
        If not specified, the first button receives focus. Useful for guiding user toward safe choice.

    .PARAMETER HeaderForegroundColor
        The foreground color of the message text. Default is Green.

    .PARAMETER HeaderBackgroundColor
        The background color of the message text. Default is the current console background color.

    .PARAMETER ButtonForegroundColor
        The foreground color of buttons when not focused. Default is the current console foreground color.

    .PARAMETER ButtonBackgroundColor
        The background color of buttons when not focused. Default is the current console background color.

    .PARAMETER FocusedButtonForegroundColor
        The foreground color of the focused button. Default is the current console background color (inverted).

    .PARAMETER FocusedButtonBackgroundColor
        The background color of the focused button. Default is the current console foreground color (inverted).

    .OUTPUTS
        Returns a string indicating the user's choice: "Yes", "No", or "Cancel".

    .EXAMPLE
        $choice = Invoke-YesNoCLIDialog -Message "Do you want to continue?"
        if ($choice -eq "Yes") {
            Write-Host "Continuing..."
        }

        Displays a Yes/No/Cancel dialog and acts based on user choice.

    .EXAMPLE
        $choice = Invoke-YesNoCLIDialog -Message "Delete this file?" -YN -Recommended "No"
        if ($choice -eq "Yes") {
            Remove-Item $file
        }

        Displays a Yes/No dialog with No as the recommended (default focused) option.

    .EXAMPLE
        $result = Invoke-YesNoCLIDialog -Message "Save changes before closing?" `
            -YesButtonText "&Save" -NoButtonText "&Discard" -CancelButtonText "&Cancel" `
            -Vertical

        Displays a custom-labeled vertical dialog for save confirmation.

    .EXAMPLE
        $choice = Invoke-YesNoCLIDialog -Message "Proceed with installation?" `
            -YNC -SpaceBefore 10 -HeaderForegroundColor Yellow

        Displays a Yes/No/Cancel dialog with 10-space indentation and yellow message.

    .EXAMPLE
        $choice = Invoke-YesNoCLIDialog -Message "Decline terms of service?" -NC

        Displays a No/Cancel dialog (no Yes option) for declining agreements.

    .NOTES
        Module: CLIDialog
        Author: Loïc Ade
        Created: 2025-10-20
        Version: 1.1.0
        Dependencies: New-CLIDialogText, New-CLIDialogSpace, New-CLIDialogButton, New-CLIDialogObjectsRow, New-CLIDialog, Invoke-CLIDialog

        This function is a high-level convenience wrapper around New-CLIDialog. It simplifies
        the common pattern of Yes/No/Cancel confirmation dialogs.

        PARAMETER SETS:
        - YNC (default): Displays Yes, No, and Cancel buttons
        - NC: Displays only No and Cancel buttons (no affirmative action)
        - YN: Displays only Yes and No buttons (no cancellation option)

        KEYBOARD SHORTCUTS:
        - Y: Yes button (default, customizable via YesKeyboard)
        - N: No button (default, customizable via NoKeyboard)
        - C: Cancel button (default, customizable via CancelKeyboard)
        - Escape: Always mapped to Cancel button (when present)
        - Enter: Activates the focused button
        - Arrow keys/Tab: Navigate between buttons

        LAYOUT MODES:
        - Horizontal (default): Buttons arranged side-by-side
        - Vertical: Buttons arranged top-to-bottom (use -Vertical switch)

        RECOMMENDED OPTION:
        - Use -Recommended to pre-focus the safest or most common choice
        - Example: -Recommended "No" for potentially destructive operations
        - Example: -Recommended "Yes" for routine confirmations

        CUSTOMIZATION:
        - All button text can be customized for internationalization
        - All colors can be customized to match application theme
        - Keyboard shortcuts can be changed to avoid conflicts

        RETURN VALUE:
        - Always returns a string: "Yes", "No", or "Cancel"
        - String matches the Action property of the selected button
        - Can be used directly in if/switch statements

        CHANGELOG:

        Version 1.1.0 - 2026-04-04 - Loïc Ade
            - Added theme support via Get-CLIDialogTheme for default colors

        Version 1.0.0 - 2025-10-20 - Loïc Ade
            - Initial release
            - Three parameter sets: YNC, NC, YN
            - Horizontal and vertical layouts
            - Customizable button text and keyboard shortcuts
            - Recommended option for default focus
            - Color customization for message and buttons
            - Automatic Escape key mapping to Cancel
            - Returns action string for easy conditional logic
    #>
    [CmdletBinding(DefaultParameterSetName = "YNC")]
    Param(
        [Parameter(Mandatory)]
        [string]$Message,
        [ValidateScript({ $_ -is [System.Collections.IDictionary] -or $_ -is [pscustomobject] })]
        [object]$InputObject,
        [string]$InputObjectHeader,
        [Parameter(ParameterSetName = "YNC")]
        [switch]$YNC,
        [Parameter(ParameterSetName = "NC")]
        [switch]$NC,
        [Parameter(ParameterSetName = "YN")]
        [switch]$YN,
        [string]$YesButtonText = "&Yes",
        [System.ConsoleKey]$YesKeyboard = ([System.ConsoleKey]::Y),
        [string]$NoButtonText = "&No",
        [System.ConsoleKey]$NoKeyboard = ([System.ConsoleKey]::N),
        [string]$CancelButtonText = "&Cancel",
        [System.ConsoleKey]$CancelKeyboard = ([System.ConsoleKey]::C),
        [switch]$Vertical,
        [uint16]$SpaceBefore = 5,
        [AllowEmptyString()]
        [ValidateSet("Yes", "No", "Cancel")]
        [string]$Recommended,
        [System.ConsoleColor]$HeaderForegroundColor = (Get-CLIDialogTheme "HeaderForegroundColor"),
        [System.ConsoleColor]$HeaderBackgroundColor = (Get-CLIDialogTheme "HeaderBackgroundColor"),
        [System.ConsoleColor]$ButtonForegroundColor = (Get-CLIDialogTheme "ForegroundColor"),
        [System.ConsoleColor]$ButtonBackgroundColor = (Get-CLIDialogTheme "BackgroundColor"),
        [System.ConsoleColor]$FocusedButtonForegroundColor = (Get-CLIDialogTheme "FocusedForegroundColor"),
        [System.ConsoleColor]$FocusedButtonBackgroundColor = (Get-CLIDialogTheme "FocusedBackgroundColor")
    )
    $aCliDialogRows = @()
    if ($null -ne $InputObject) {
        $aProperties = @(if ($InputObject -is [System.Collections.IDictionary]) {
            foreach ($oKey in $InputObject.Keys) { [pscustomobject]@{ Name = [string]$oKey; Value = $InputObject[$oKey] } }
        } else {
            foreach ($oProperty in $InputObject.PSObject.Properties) { [pscustomobject]@{ Name = $oProperty.Name; Value = $oProperty.Value } }
        })
        if ($aProperties.Count -gt 0) {
            $aCliDialogRows += New-CLIDialogSeparator -AutoLength -Text $InputObjectHeader -ForegroundColor Blue
            $iHeaderWidth = ($aProperties | ForEach-Object { $_.Name.Length } | Measure-Object -Maximum).Maximum
            foreach ($oProperty in $aProperties) {
                $aText = @(foreach ($oValue in @($oProperty.Value)) {
                    if ($null -eq $oValue) { '(null)' }
                    elseif ($oValue -is [System.Security.SecureString] -or $oValue -is [System.Management.Automation.PSCredential]) { '***' }
                    else { [string]$oValue }
                })
                if ($aText.Count -eq 0) { $aText = @('(empty)') }
                $aCliDialogRows += New-CLIDialogProperty -Header $oProperty.Name -Text $aText -SeparatorLocation $iHeaderWidth `
                    -HeaderForegroundColor $HeaderForegroundColor -HeaderBackgroundColor $HeaderBackgroundColor
            }
            $aCliDialogRows += New-CLIDialogSeparator -AutoLength -ForegroundColor Blue
        }
    }
    $aCliDialogRows += New-CLIDialogText -Text $Message -ForegroundColor $HeaderForegroundColor -BackgroundColor $HeaderBackgroundColor -AddNewLine
    if ($Vertical) {
        if ($PSCmdlet.ParameterSetName.Contains("Y")) {
            $aCliDialogRows += if ($SpaceBefore -gt 0) {
                New-CLIDialogObjectsRow -Row @(
                    New-CLIDialogSpace -Length $SpaceBefore
                    New-CLIDialogButton -Text $YesButtonText -Keyboard $YesKeyboard -Yes
                )
            } else {
                New-CLIDialogObjectsRow -Row @(New-CLIDialogButton -Text $YesButtonText -Keyboard $YesKeyboard -Yes)
            }    
        }
        $aCliDialogRows += if ($SpaceBefore -gt 0) {
            New-CLIDialogObjectsRow -Row @(
                New-CLIDialogSpace -Length $SpaceBefore
                New-CLIDialogButton -Text $NoButtonText -Keyboard $NoKeyboard -No
            )
        } else {
            New-CLIDialogObjectsRow -Row @(New-CLIDialogButton -Text $NoButtonText -Keyboard $NoKeyboard -No)
        }
        if ($PSCmdlet.ParameterSetName.Contains("C")) {
            $aCliDialogRows += if ($SpaceBefore -gt 0) {
                New-CLIDialogObjectsRow -Row @(
                    New-CLIDialogSpace -Length $SpaceBefore
                    New-CLIDialogButton -Text $CancelButtonText -Keyboard $CancelKeyboard -Cancel
                )
            } else {
                New-CLIDialogObjectsRow -Row @(New-CLIDialogButton -Text $CancelButtonText -Keyboard $CancelKeyboard -Cancel)
            }
        }
    } else {
        $oRow = @()
        if ($SpaceBefore -gt 0) {
            $oRow += New-CLIDialogSpace -Length $SpaceBefore
        }
        if ($PSCmdlet.ParameterSetName.Contains("Y")) {
            $oRow += New-CLIDialogButton -Text $YesButtonText -Keyboard $YesKeyboard -Yes
        }
        $oRow += New-CLIDialogButton -Text $NoButtonText -Keyboard $NoKeyboard -No
        if ($PSCmdlet.ParameterSetName.Contains("C")) {
            $oRow += New-CLIDialogButton -Text $CancelButtonText -Keyboard $CancelKeyboard -Cancel
        }
        $aCliDialogRows += New-CLIDialogObjectsRow -Row $oRow
    }
    $hDialogArgs = @{
        Rows = $aCliDialogRows
    }
    if ($PSCmdlet.ParameterSetName.Contains("C")) {
        $hDialogArgs.EscapeObject = New-CLIDialogButton -Text $CancelButtonText -Keyboard $CancelKeyboard -Cancel
    }
    $oDialog = New-CLIDialog -Rows $aCliDialogRows
    if ($Recommended) {
        if ($Vertical) {
            # Each button is in its own Row — find the Row containing the recommended button
            $oRecommendedRow = $oDialog.DynamicRows | Where-Object {
                $_.RowContent | Where-Object { $_.Action -eq $Recommended }
            }
            if ($oRecommendedRow) {
                $oDialog.FocusedRow = $oRecommendedRow.DynamicRowId
            }
        } else {
            # All buttons are in a single Row — set FocusedItem on that Row
            $oRow = $oDialog.DynamicRows[0]
            for ($i = 0; $i -lt $oRow.RowContent.Count; $i++) {
                if ($oRow.RowContent[$i].Action -eq $Recommended) {
                    $oRow.FocusedItem = $oRow.ObjectsIndex.IndexOf($i)
                    break
                }
            }
        }
    }
    $oDialogResult = Invoke-CLIDialog $oDialog
    return $oDialogResult.Action
}
