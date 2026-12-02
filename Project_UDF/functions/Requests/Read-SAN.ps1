function Read-SAN {
    Param(
        [string]$CommonName,
        [switch]$AskForValidation,
        [switch]$AllowBack,
        [hashtable]$PreviousValues
    )
    Begin {
        function Read-SANIPandDNS {
            Param([string]$DefaultValue, [switch]$AllowBack)
            $hProperties = [ordered]@{
                IP = @{Regex = Get-IPRegex -FullLine; IgnoreOtherRegex = $true}
                DNS = @{Regex = Get-DNSRegex -FullLine -AllowWildcard}
            }
            $hParams = @{
                Header = "Subject Alternative Names"
                TextBoxHeader = "DNS / IP"
                HintMessage = "Enter DNS names and IP addresses, one per line.`nUse Tab or Down arrow on the last line to navigate to the buttons."
                VisibleLines = 4
                GroupByProperties = $hProperties
                AllowBack = $AllowBack
            }
            if ($DefaultValue) {
                $hParams.DefaultValue = $DefaultValue
            }
            return Read-CLIDialogArray @hParams
        }
    }
    Process {
        $bResultOK = $false
        $hResult = @{}

        # If previous values exist, start at the validation step
        $bSkipInput = $false
        if ($PreviousValues -and ($PreviousValues.SANdns -or $PreviousValues.SANipaddress)) {
            $hResult = $PreviousValues.Clone()
            $bSkipInput = $true
        }

        while (-not $bResultOK) {
            if (-not $bSkipInput) {
                $sDefaultValue = if ($hResult.SANdns -or $hResult.SANipaddress) {
                    ((@($hResult.SANdns) + @($hResult.SANipaddress)) | Where-Object { $_ }) -join "`n"
                } else { $null }
                $hSANs = Read-SANIPandDNS -DefaultValue $sDefaultValue -AllowBack:$AllowBack
                # Handle Back
                if ($hSANs.PSTypeNames -and $hSANs.PSTypeNames[0] -like "DialogResult.Action.*") {
                    return $hSANs
                }
                if (-not ($CommonName -in $hSANs.DNS)) {
                    $sAnswer = Invoke-YesNoCLIDialog -Message "The Common Name of the certificate ($CommonName) should be in subject alternative names" `
                                                     -Vertical -YN -YesButtonText "Include in DNS SAN" `
                                                     -NoButtonText "Do not include in SAN"
                    if ($sAnswer -eq "Yes") {
                        $hSANs.DNS += $CommonName
                    }
                }
                $hResult = @{}
                if ($hSANs.DNS.Count -gt 0) {
                    $hResult.SANdns = $hSANs.DNS
                }
                if ($hSANs.IP.Count -gt 0) {
                    $hResult.SANipaddress = $hSANs.IP
                }
            }
            $bSkipInput = $false

            if ($AskForValidation.IsPresent) {
                Write-Host "Entered subject alternative names:"
                Write-Host "DNS = $($hResult.SANdns -join ",")"
                Write-Host "IP = $($hResult.SANipaddress -join ",")"
                $hYNCParams = @{
                    Message = "Do you accept these subject alternative names?"
                    Vertical = $true
                    YesButtonText = "&Yes"
                    NoButtonText = "&No, change subject alternative names"
                    CancelButtonText = "&Back"
                }
                if ($AllowBack) {
                    $hYNCParams.YNC = $true
                } else {
                    $hYNCParams.YN = $true
                }
                $oAnswer = Invoke-YesNoCLIDialog @hYNCParams
                switch ($oAnswer) {
                    "Yes" {
                        $bResultOK = $true
                    }
                    "Cancel" {
                        return New-DialogResultAction -Action "Back"
                    }
                    default {
                        $hResult = @{}
                    }
                }
            } else {
                $bResultOK = $true
            }
        }

        return $hResult
    }
}
