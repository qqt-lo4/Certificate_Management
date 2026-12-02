function Read-CertObjectAndSAN {
    [CmdletBinding()]
    Param(
        [hashtable]$PreviousValues,
        [switch]$AllowBack
    )
    $sFreeStringRegex = "^$|^[0-9a-zA-Zéèàùêëîï _.-]+$"
    $hCertProps = [ordered]@{
        CommonName = @{regex = "^[0-9a-zA-Z ._*-]+$"}
        Organisation = @{regex = $sFreeStringRegex}
        OrganisationalUnit = @{regex = $sFreeStringRegex}
        Locality = @{regex = $sFreeStringRegex}
        State = @{regex = $sFreeStringRegex}
        CountryCode = @{regex = "^$|^..$"}
    }
    $sIPRegex = Get-IPRegex -FullLine
    $sDNSRegex = Get-DNSRegex -FullLine -AllowWildcard
    $sSANTextBoxName = "SAN"

    $hPreviousCertObj = if ($PreviousValues -and $PreviousValues.CertificateObject) { $PreviousValues.CertificateObject } else { @{} }
    $hPreviousSAN = if ($PreviousValues -and $PreviousValues.SAN) { $PreviousValues.SAN } else { @{} }
    $sDefaultSAN = if ($hPreviousSAN.SANdns -or $hPreviousSAN.SANipaddress) {
        ((@($hPreviousSAN.SANdns) + @($hPreviousSAN.SANipaddress)) | Where-Object { $_ }) -join "`n"
    } else { "" }

    $cSeparator = [System.ConsoleColor]::Blue
    $cHeader = Get-CLIDialogTheme "HeaderForegroundColor"
    $cHint = Get-CLIDialogTheme "HintColor"

    $aDialogLines = @()
    $aDialogLines += New-CLIDialogSeparator -AutoLength -Text "Please enter certificate object" -ForegroundColor $cSeparator
    foreach ($k in $hCertProps.Keys) {
        $hTB = @{
            Header = $k
            Name = $k
            HeaderAlign = "Left"
            Prefix = "  "
            FocusedPrefix = "> "
            HeaderForegroundColor = $cHeader
            Regex = $hCertProps[$k].regex
        }
        if ($hPreviousCertObj.$k) { $hTB.Text = [string]$hPreviousCertObj.$k }
        $aDialogLines += New-CLIDialogTextBox @hTB
    }

    $aDialogLines += New-CLIDialogSeparator -AutoLength -Text "Subject Alternative Names" -ForegroundColor $cSeparator
    $aDialogLines += New-CLIDialogText -Text "Enter DNS names and IP addresses, one per line." -ForegroundColor $cHint -AddNewLine

    $sbSANValidation = {
        param($text)
        foreach ($sLine in $text.Split("`n")) {
            $sTrim = $sLine.Trim()
            if ($sTrim.Length -gt 0 -and $sTrim -notmatch $sIPRegex -and $sTrim -notmatch $sDNSRegex) {
                return $false
            }
        }
        return $true
    }.GetNewClosure()

    $hSANTB = @{
        Header = "DNS / IP"
        Name = $sSANTextBoxName
        MultiLine = $true
        VisibleLines = 4
        Prefix = "  "
        FocusedPrefix = "> "
        HeaderForegroundColor = $cHeader
        ValidationScript = $sbSANValidation
        ValidationErrorReason = "each line must be a valid DNS name or IP address"
    }
    if ($sDefaultSAN) { $hSANTB.Text = $sDefaultSAN }
    $aDialogLines += New-CLIDialogTextBox @hSANTB

    $aDialogLines += New-CLIDialogSeparator -AutoLength -ForegroundColor $cSeparator
    $aButtons = @(New-CLIDialogButton -Text "&Ok" -Validate)
    if ($AllowBack) { $aButtons += New-CLIDialogButton -Text "&Back" -Back }
    $aDialogLines += New-CLIDialogObjectsRow -Header " " -Prefix "  " -FocusedPrefix "> " -HeaderSeparator "  " -Row $aButtons

    $oDialogResult = Invoke-CLIDialog -InputObject $aDialogLines -Validate -ErrorDetails
    if ($oDialogResult.Action -eq "Back") {
        return New-DialogResultAction -Action "Back"
    }
    if ($oDialogResult.Action -ne "Validate") {
        return $null
    }

    $hFormValues = $oDialogResult.DialogResult.Form.GetValue($true)
    $hCertObject = [ordered]@{}
    foreach ($k in $hCertProps.Keys) {
        $hCertObject[$k] = $hFormValues[$k]
    }

    $aSANLines = $hFormValues[$sSANTextBoxName].Split("`n") |
        ForEach-Object { $_.Trim() } |
        Where-Object { $_.Length -gt 0 }
    $aDNS = @()
    $aIP = @()
    foreach ($sLine in $aSANLines) {
        if ($sLine -match $sIPRegex) {
            $aIP += $sLine
        } elseif ($sLine -match $sDNSRegex) {
            $aDNS += $sLine
        }
    }

    $sCN = $hCertObject.CommonName
    if ($sCN -and ($aDNS -notcontains $sCN)) {
        $sAnswer = Invoke-YesNoCLIDialog -Message "The Common Name of the certificate ($sCN) should be in subject alternative names" `
                                         -Vertical -YN -YesButtonText "Include in DNS SAN" `
                                         -NoButtonText "Do not include in SAN"
        if ($sAnswer -eq "Yes") { $aDNS += $sCN }
    }

    $hSAN = @{}
    if ($aDNS.Count -gt 0) { $hSAN.SANdns = $aDNS }
    if ($aIP.Count -gt 0) { $hSAN.SANipaddress = $aIP }

    return @{
        CertificateObject = $hCertObject
        SAN = $hSAN
    }
}
