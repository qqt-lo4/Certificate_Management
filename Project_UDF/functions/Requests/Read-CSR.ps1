function Read-CSR {
    Param(
        [switch]$ItemsMode,
        [hashtable]$InitialValues
    )
    $aCertAndSANSteps = @(if ($ItemsMode) {
        New-CLIDialogWizardStep -PropertyName "CertAndSAN" -ScriptBlock {
            param($result)
            return Read-CertObjectAndSAN -PreviousValues $result.CertAndSAN -AllowBack
        }
    } else {
        New-CLIDialogWizardStep -PropertyName "CertificateObject" -ScriptBlock {
            param($result)
            $sPreviousDN = if ($result.CertificateObject) { $result.CertificateObject.Subject } else { "" }
            $oResult = Read-CLIDialogDN -Header "Please enter certificate object as DN format" -AllowBack -DefaultValue $sPreviousDN
            if ($null -ne $oResult -and $oResult.PSTypeNames -and $oResult.PSTypeNames[0] -eq "DialogResult.Action.Back") {
                return $oResult
            }
            return [ordered]@{Subject = $oResult}
        }
        New-CLIDialogWizardStep -PropertyName "SAN" -ScriptBlock {
            param($result)
            $hPreviousSAN = if ($result.SAN -and ($result.SAN.SANdns -or $result.SAN.SANipaddress)) { $result.SAN } else { $null }
            return Read-SAN -CommonName $result.CertificateObject.CommonName -AskForValidation -AllowBack -PreviousValues $hPreviousSAN
        }
    })
    $steps = $aCertAndSANSteps + @(
        New-CLIDialogWizardStep -PropertyName "CA" -ScriptBlock {
            param($result)
            $sDefaultCA = if ($result.CA -and $result.CA.PSObject.TypeNames[0] -eq "ADcertificationAuthority") { $result.CA.Name } else { "" }
            if ($ScriptConfig.CAFilter -and ($ScriptConfig.CAFilter -ne "")) {
                return Read-CA $ScriptConfig.CAFilter -DefaultCAName $sDefaultCA
            } else {
                return Read-CA -DefaultCAName $sDefaultCA
            }
        }
        New-CLIDialogWizardStep -PropertyName "Template" -ScriptBlock {
            param($result)
            $sDefaultTemplate = if ($result.Template -and $result.Template.CertificateTemplate) { $result.Template.CertificateTemplate } else { "" }
            if (($null -ne $result.CA) -and ($result.CA.PSObject.TypeNames[0] -eq "ADcertificationAuthority")) {
                if ($ScriptConfig.TemplateFilter -and ($ScriptConfig.TemplateFilter -ne "")) {
                    return Read-TemplateName -CA $result.CA.Name -TemplateFilter $ScriptConfig.TemplateFilter -DefaultTemplateName $sDefaultTemplate
                } else {
                    return Read-TemplateName -CA $result.CA.Name -DefaultTemplateName $sDefaultTemplate
                }
            }
            return @{}
        }
        New-CLIDialogWizardStep -PropertyName "KeyPassword" -ScriptBlock {
            param($result)
            $sPreviousPwd = if ($result.KeyPassword -and $result.KeyPassword.KeyPassword) { $result.KeyPassword.KeyPassword } else { $null }
            return Read-KeyPassword -AllowBack -DefaultValue $sPreviousPwd
        }
        New-CLIDialogWizardStep -PropertyName "FileNames" -ScriptBlock {
            param($result)
            $sPreviousName = if ($result.FileNames -and $result.FileNames.FriendlyName) {
                $result.FileNames.FriendlyName
            } elseif ($result.CertAndSAN -and $result.CertAndSAN.CertificateObject.CommonName) {
                $result.CertAndSAN.CertificateObject.CommonName
            } elseif ($result.CertificateObject -and $result.CertificateObject.Subject -match "CN=([^,]+)") {
                $matches[1]
            } else {
                ""
            }
            return Read-FileNames -DefaultFriendlyName $sPreviousName -AllowBack
        }
    )

    $oWizardResult = Invoke-CLIDialogWizard -Steps $steps -InitialObject $InitialValues

    # Handle Back/Exit
    if ($oWizardResult.PSTypeNames -and $oWizardResult.PSTypeNames[0] -like "DialogResult.Action.*") {
        return $oWizardResult
    }

    # Build the CSR hashtable from wizard results
    $hCSR = @{}
    if ($ItemsMode) {
        $hCSR += $oWizardResult.CertAndSAN.CertificateObject
        $hCSR += $oWizardResult.CertAndSAN.SAN
    } else {
        $hCSR += $oWizardResult.CertificateObject
        $hCSR += $oWizardResult.SAN
    }
    if ($oWizardResult.Template.Count -gt 0) {
        $hCSR += $oWizardResult.Template
    }
    $hCSR += $oWizardResult.KeyPassword
    $hCSR += $oWizardResult.FileNames

    $hMoreInfo = if (($null -ne $oWizardResult.CA) -and ($oWizardResult.CA.PSObject.TypeNames[0] -eq "ADcertificationAuthority")) {
        $sPKIServer = (Get-CAEnrollmentServices -NameFilter ("^" + $oWizardResult.CA.Name + "$")).DNSHostName
        @{
            PKIServer = $sPKIServer
            CAName = $oWizardResult.CA.Name
        }
    } else {
        @{
            PKIServer = ""
            CAName = ""
        }
    }

    return @{
        CSR = $hCSR
        MoreInfo = $hMoreInfo
    }
}
