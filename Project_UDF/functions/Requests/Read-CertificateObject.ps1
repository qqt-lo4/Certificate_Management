function Read-CertificateObject {
    $Menu = New-Menu -Text "Please specify the certificate object" -Content @(
        New-MenuItem -Text "&Full Object DN" -Content {
            $oResult = Read-CLIDialogDN -Header "Please enter certificate object as DN format" -AllowBack
            if ($null -ne $oResult -and $oResult.PSTypeNames -and $oResult.PSTypeNames[0] -eq "DialogResult.Action.Back") {
                return $null
            }
            return [ordered]@{Subject = $oResult}
        }
        New-MenuItem -Text "&Ask for items (recommended)" -Content {
            $sFreeStringRegex = "^$|^[0-9a-zA-Zéèàùêëîï _.-]+$"
            $hCertProps = [ordered]@{
                CommonName = @{regex = "^[0-9a-zA-Z ._*-]+$"}
                Organisation = @{regex = $sFreeStringRegex}
                OrganisationalUnit = @{regex = $sFreeStringRegex}
                Locality = @{regex = $sFreeStringRegex}
                State = @{regex = $sFreeStringRegex}
                CountryCode = @{regex = "^$|^..$"}
            }
            $oResult = Read-CLIDialogHashtable -Properties $hCertProps -AllowBack
            if ($null -ne $oResult -and $oResult.PSTypeNames -and $oResult.PSTypeNames[0] -eq "DialogResult.Action.Back") {
                return $null
            }
            return $oResult
        } -Recommended
    ) -SeparatorColor Blue -OtherMenuItems @(
        New-MenuAction -Back -Text "&Back"
        New-MenuAction -Exit -Text "&Exit"
    )
    return Invoke-Menu -Menu $Menu
}
