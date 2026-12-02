function Read-TemplateName {
    Param(
        [object]$CA = (Read-CA),
        [string]$TemplateFilter,
        [string]$DefaultTemplateName
    )
    $aCT = if ($CA) {
        $sCAName = if ($CA.PSObject.TypeNames[0] -eq "ADcertificationAuthority") {
            $CA.Name
        } else {
            $CA
        }
        Get-PublishedCertificateTemplates -CA $sCAName
    } else {
        Get-PublishedCertificateTemplates
    }
    if ($TemplateFilter) {
        $aCT = $aCT | Where-Object { $_.name -match $TemplateFilter }
    }
    $aOtherButtons = @(
        New-CLIDialogButton -Text "Type another template name (for an external PKI)" -Other -Object {
            return Read-Host -Prompt "Type another template name"
        }
        New-CLIDialogButton -Text "&Back" -Back
    )
    $hSelectParams = @{
        Objects = $aCT
        SelectedColumns = @{ l = "Template Name"; e = { $_.displayname} }
        SelectHeaderMessage = "Please select the template name"
        HeaderColor = [System.ConsoleColor]::Blue
        OtherMenuItems = $aOtherButtons
        FooterMessage = ""
        SeparatorColor = [System.ConsoleColor]::Blue
        HeaderTextInSeparator = $true
        Space = $true
        DontShowPageNumberWhenOnlyOnePage = $true
    }
    if ($DefaultTemplateName) {
        $hSelectParams.SelectedObjects = @($DefaultTemplateName)
        $hSelectParams.SelectedObjectsUniqueProperty = "name"
    }
    $oItem = Select-CLIDialogObjectInArray @hSelectParams
    if ($oItem.PSTypeNames -and $oItem.PSTypeNames[0] -eq "DialogResult.Action.Back") {
        return New-DialogResultAction -Action "Back"
    }
    $hResult = @{}
    if ($oItem.Type -eq "Value") {
        $hResult.Add("CertificateTemplate", $oItem.Value.name)
    } else {
        if ($oItem.Value -ne "") {
            $hResult.Add("CertificateTemplate", $oItem.Value)
        }
    }
    return $hResult
}
