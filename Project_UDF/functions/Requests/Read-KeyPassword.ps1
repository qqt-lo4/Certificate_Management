function Read-KeyPassword {
    Param(
        [securestring]$DefaultValue,
        [switch]$AllowBack
    )
    $oResult = Read-CLIDialogNewPassword `
        -Header "Private key password" `
        -ErrorNotMatching "Key passwords are not the same, please try again" `
        -AllowEmpty `
        -EmptyConfirmMessage "The entered password is empty. Do you confirm the private key will not be protected?" `
        -EmptyConfirmYes "Yes, keep the key without password" `
        -EmptyConfirmNo "No, enter a password" `
        -AllowBack:$AllowBack `
        -DefaultValue $DefaultValue
    if ($null -ne $oResult -and $oResult.PSTypeNames -and $oResult.PSTypeNames[0] -eq "DialogResult.Action.Back") {
        return $oResult
    }
    if ($null -eq $oResult -or $oResult.Length -eq 0) {
        return @{}
    } else {
        return @{KeyPassword = $oResult}
    }
}
