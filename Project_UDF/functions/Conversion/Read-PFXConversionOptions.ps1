function Read-PFXConversionOptions {
    Param(
        [switch]$AllowBack
    )
    $cSep = [System.ConsoleColor]::Blue
    $cHint = Get-CLIDialogTheme "HintColor"

    $aLines = @()
    $aLines += New-CLIDialogSeparator -AutoLength -Text "Output container" -ForegroundColor $cSep
    $aLines += New-CLIDialogObjectsRow -Name "Container" -Header "Container" -MandatoryRadioButtonValue -Row @(
        New-CLIDialogRadioButton -Text "&PFX" -Enabled $true -Object "PFX"
        New-CLIDialogRadioButton -Text "PEM co&mbined" -Enabled $false -Object "PEMCombined"
        New-CLIDialogRadioButton -Text "PEM &separate" -Enabled $false -Object "PEMSeparate"
        New-CLIDialogRadioButton -Text "&DER (cert only)" -Enabled $false -Object "DER"
    )

    $aLines += New-CLIDialogSeparator -AutoLength -Text "Include" -ForegroundColor $cSep
    $aLines += New-CLIDialogCheckBox -Name "IncludeChain" -Text "Chain (&intermediates)" -Enabled $true -AddNewLine
    $aLines += New-CLIDialogCheckBox -Name "IncludeRoot"  -Text "&Root CA" -Enabled $false -AddNewLine
    $aLines += New-CLIDialogCheckBox -Name "IncludeKey"   -Text "Private &key (PEM only)" -Enabled $true -AddNewLine

    $aLines += New-CLIDialogSeparator -AutoLength -Text "Private key" -ForegroundColor $cSep
    $aLines += New-CLIDialogObjectsRow -Name "KeyFormat" -Header "Format    " -MandatoryRadioButtonValue -Row @(
        New-CLIDialogRadioButton -Text "PKCS#&8" -Enabled $true -Object "PKCS8"
        New-CLIDialogRadioButton -Text "PKCS#&1 (RSA)" -Enabled $false -Object "PKCS1"
    )
    $aLines += New-CLIDialogObjectsRow -Name "Protection" -Header "Protection" -MandatoryRadioButtonValue -Row @(
        New-CLIDialogRadioButton -Text "&Encrypted (password)" -Enabled $true -Object "Encrypt"
        New-CLIDialogRadioButton -Text "&Unencrypted" -Enabled $false -Object "Plain"
    )

    $aLines += New-CLIDialogText -Text "An unencrypted private key (or a PFX without password) will be stored inside a password-protected ZIP." -ForegroundColor $cHint -AddNewLine

    $aLines += New-CLIDialogSeparator -AutoLength -ForegroundColor $cSep
    $aButtons = @(New-CLIDialogButton -Text "&Ok" -Validate)
    if ($AllowBack) { $aButtons += New-CLIDialogButton -Text "&Back" -Back }
    $aLines += New-CLIDialogObjectsRow -Header " " -Prefix "  " -FocusedPrefix "> " -HeaderSeparator "  " -Row $aButtons

    $oDialogResult = Invoke-CLIDialog -InputObject $aLines -Validate -ErrorDetails
    if ($oDialogResult.Action -eq "Back") { return New-DialogResultAction -Action "Back" }
    if ($oDialogResult.Action -ne "Validate") { return $null }

    $hForm = $oDialogResult.DialogResult.Form.GetValue($true)
    return @{
        Container    = $hForm["Container"]
        IncludeChain = [bool]$hForm["IncludeChain"]
        IncludeRoot  = [bool]$hForm["IncludeRoot"]
        IncludeKey   = [bool]$hForm["IncludeKey"]
        KeyFormat    = $hForm["KeyFormat"]
        Protection   = $hForm["Protection"]
    }
}
