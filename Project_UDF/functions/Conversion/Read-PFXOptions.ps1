function Read-PFXOptions {
    $hRow = @{ Prefix = "  "; FocusedPrefix = "> " }
    $aLines = @(
        New-CLIDialogSeparator -AutoLength -Text "Create PFX from files" -ForegroundColor Blue
        New-CLIDialogTextBox @hRow -Name "FriendlyName" -Header "PFX friendly name"
        New-CLIDialogTextBox @hRow -Name "PrivateKey" -Header "Private key file" -Regex "\S" -ValidationErrorReason "Enter the private key path"
        New-CLIDialogTextBox @hRow -Name "KeyPassword" -Header "Private key password" -PasswordChar "*"
        New-CLIDialogTextBox @hRow -Name "CertificateFiles" -Header "Certificates (one path per line)" `
            -MultiLine -VisibleLines 4 -Regex "\S" -ValidationErrorReason "Enter at least one certificate path"
        New-CLIDialogObjectsRow @hRow -Header "Other certificates" -Row @(
            New-CLIDialogCheckBox -Name "IncludeOSStore" -Text "Find missing certificates in Windows &stores" -Enabled $true
        )
        New-CLIDialogTextBox @hRow -Name "OutPFXFile" -Header "Output PFX file or folder" `
            -ValidationErrorReason "Enter an existing folder or the full path of a new .pfx file" -ValidationScript {
                param($text)
                $path = $text.Trim().Trim('"')
                if (-not $path) { return $false }
                if (Test-Path -LiteralPath $path -PathType Container) { return $true }
                return ($path -match '^(?:[A-Za-z]:\\|\\\\).+\.pfx$' -and
                    (Test-Path -LiteralPath (Split-Path -Path $path -Parent) -PathType Container) -and
                    -not (Test-Path -LiteralPath $path))
            }
        New-CLIDialogTextBox @hRow -Name "PFXPassword" -Header "Output PFX password" -PasswordChar "*"
        New-CLIDialogObjectsRow @hRow -Header "Compatibility" -Row @(
            New-CLIDialogCheckBox -Name "WindowsPFX" -Text "&Legacy Windows (3DES/SHA-1, Server 2016 and earlier)" -Enabled $false
        )
        New-CLIDialogSeparator -AutoLength -ForegroundColor Blue
        New-CLIDialogObjectsRow @hRow -InvisibleHeader -Row @(
            New-CLIDialogButton -Text "&OK" -Validate
            New-CLIDialogButton -Text "&Back" -Back
        )
    )
    $oResult = Invoke-CLIDialog -InputObject $aLines -Validate -ErrorDetails
    if ($oResult.Action -ne "Validate") { return }

    $hForm = $oResult.DialogResult.Form.GetValue($true)
    $hForm.FriendlyName = $hForm.FriendlyName.Trim()
    $hForm.PrivateKey = $hForm.PrivateKey.Trim().Trim('"')
    $hForm.OutPFXFile = $hForm.OutPFXFile.Trim().Trim('"')
    $hForm.CertificateFiles = @($hForm.CertificateFiles -split "`n" |
        ForEach-Object { $_.Trim().Trim('"') } | Where-Object { $_ })
    return $hForm
}
