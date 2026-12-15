function Read-CertificateSourceChoice {
    # Returns "Renew", "New", "NewBlank", "Existing", or $null when the user goes back
    Param(
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$CurrentCertificate
    )
    $sHeader = "Which certificate do you want to deploy?"
    if ($CurrentCertificate) {
        $sState = if ($CurrentCertificate.NotAfter -lt (Get-Date)) { "expired on" } else { "expires on" }
        $sHeader = "Current certificate $sState $($CurrentCertificate.NotAfter). $sHeader"
    }
    $aChoices = @()
    if ($CurrentCertificate) {
        $aChoices += [pscustomobject]@{ Id = "Renew"; Text = "Renew with the same parameters (subject and SAN of the current certificate)" }
        $aChoices += [pscustomobject]@{ Id = "New"; Text = "Generate a new certificate (form pre-filled from the current one)" }
        # Useful when the current certificate is a self-signed one with wrong information
        $aChoices += [pscustomobject]@{ Id = "NewBlank"; Text = "Generate a new certificate (blank form, only the server name filled in)" }
    } else {
        $aChoices += [pscustomobject]@{ Id = "New"; Text = "Generate a new certificate with the PKI" }
    }
    $aChoices += [pscustomobject]@{ Id = "Existing"; Text = "Use an existing PFX" }

    $oResult = Select-CLIDialogObjectInArray -Objects $aChoices `
        -SelectedColumns @{ l = "Option"; e = { $_.Text } } `
        -SelectHeaderMessage $sHeader `
        -OtherMenuItems @(New-CLIDialogButton -Text "&Back" -Back) `
        -FooterMessage "" -SeparatorColor ([System.ConsoleColor]::Blue) `
        -HeaderTextInSeparator -Space -DontShowPageNumberWhenOnlyOnePage
    if (-not $oResult -or ($oResult.PSTypeNames -and $oResult.PSTypeNames[0] -like "DialogResult.Action.*")) { return $null }
    return $oResult.Value.Id
}
