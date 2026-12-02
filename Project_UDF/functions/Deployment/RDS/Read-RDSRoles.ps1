function Read-RDSRoles {
    # Broker mode only: let the user pick which RDS roles receive the new certificate.
    Param(
        [object[]]$CurrentCertificates
    )
    $aRoles = [ordered]@{
        RDGateway    = "RD &Gateway"
        RDWebAccess  = "RD &Web Access"
        RDPublishing = "RD &Publishing"
        RDRedirector = "RD &Redirector (Connection Broker SSO)"
    }
    $cSep = [System.ConsoleColor]::Blue
    $cHint = Get-CLIDialogTheme "HintColor"
    while ($true) {
        $aLines = @()
        $aLines += New-CLIDialogSeparator -AutoLength -Text "Roles to update" -ForegroundColor $cSep
        foreach ($sRole in $aRoles.Keys) {
            $oCurrent = $CurrentCertificates | Where-Object { $_.Role -eq $sRole } | Select-Object -First 1
            # Gateway / Web Access can only be set when a server of the deployment holds the role
            if ($oCurrent -and ($oCurrent.Available -eq $false)) { continue }
            $sSuffix = if ($oCurrent -and $oCurrent.NotAfter) { "   (current cert expires $($oCurrent.NotAfter))" } else { "   (not configured)" }
            $aLines += New-CLIDialogCheckBox -Name $sRole -Text ($aRoles[$sRole] + $sSuffix) -Enabled $true -AddNewLine
        }
        $aLines += New-CLIDialogText -Text "The same certificate is usually applied to all roles." -ForegroundColor $cHint -AddNewLine
        $aLines += New-CLIDialogSeparator -AutoLength -ForegroundColor $cSep
        $aLines += New-CLIDialogObjectsRow -Header " " -Prefix "  " -FocusedPrefix "> " -HeaderSeparator "  " -Row @(
            New-CLIDialogButton -Text "&Ok" -Validate
            New-CLIDialogButton -Text "&Back" -Back
        )
        $oDialogResult = Invoke-CLIDialog -InputObject $aLines -Validate -ErrorDetails
        if ($oDialogResult.Action -eq "Back") { return New-DialogResultAction -Action "Back" }
        if ($oDialogResult.Action -ne "Validate") { return $null }
        $hForm = $oDialogResult.DialogResult.Form.GetValue($true)
        $aSelected = @($aRoles.Keys | Where-Object { $hForm.Contains($_) -and [bool]$hForm[$_] })
        if ($aSelected.Count -gt 0) { return $aSelected }
        Write-Host "Please select at least one role." -ForegroundColor Yellow
    }
}
