function Show-ExpiringCertificates_CLI {
    $iDaysAhead = 30
    if (-not [int]::TryParse([string]$ScriptConfig.ReportDaysAhead, [ref]$iDaysAhead) -or $iDaysAhead -lt 1) { $iDaysAhead = 30 }
    $hReportProperties = [ordered]@{
        ReportDaysAhead = @{ Text = [string]$iDaysAhead; Regex = '^[0-9]+$' }
        ReportTemplateFilter = @{ Text = [string]$ScriptConfig.ReportTemplateFilter }
        ReportTemplateExcludeFilter = @{ Text = [string]$ScriptConfig.ReportTemplateExcludeFilter }
    }
    while ($true) {
        $oReportParameters = Read-CLIDialogHashtable -Properties $hReportProperties `
            -Header "Expiring certificate report parameters" -AllowCancel
        if ($null -eq $oReportParameters) { return }
        foreach ($sProperty in $hReportProperties.Keys) {
            $hReportProperties[$sProperty].Text = [string]$oReportParameters[$sProperty]
        }

        if (-not [int]::TryParse([string]$oReportParameters.ReportDaysAhead, [ref]$iDaysAhead) -or
            $iDaysAhead -lt 1 -or $iDaysAhead -gt 36500) {
            Write-Host "ReportDaysAhead must be between 1 and 36500." -ForegroundColor Red
            continue
        }
        $sTemplateFilter = [string]$oReportParameters.ReportTemplateFilter
        $sTemplateExcludeFilter = [string]$oReportParameters.ReportTemplateExcludeFilter
        $bValidFilters = $true
        foreach ($sFilter in @($sTemplateFilter, $sTemplateExcludeFilter) | Where-Object { $_ }) {
            try { $null = [regex]::new($sFilter) } catch {
                Write-Host "Invalid report template regular expression: $sFilter" -ForegroundColor Red
                $bValidFilters = $false
            }
        }
        if ($bValidFilters) { break }
    }

    $oCredential = $Global:PKICredential
    if ($null -eq $oCredential) {
        $oCredential = Read-CLIDialogCredential -Message "Enter credentials to query the PKI" -AddCancel
        if ($null -eq $oCredential) { return }
        $Global:PKICredential = $oCredential
    }

    try {
        $aExpiringCertificates = @(Get-ExpiringCAIssuedCertificates -Credential $oCredential `
            -DaysAhead $iDaysAhead -TemplateFilter $sTemplateFilter `
            -ExcludedTemplateFilter $sTemplateExcludeFilter -IncludeCertificate -CheckRevocation)
    } catch {
        Write-Warning "Could not list expiring certificates: $_"
        return
    }
    if ($aExpiringCertificates.Count -eq 0) {
        Write-Host "No certificates expire within the next $iDaysAhead day(s) after filtering and renewal deduplication." -ForegroundColor Green
        return
    }

    $aRows = @($aExpiringCertificates | ForEach-Object {
        $aSANParts = @()
        if ($_.SAN) {
            foreach ($sType in $_.SAN.Keys) {
                $aValues = @($_.SAN[$sType] | Where-Object { $null -ne $_ -and [string]$_ -ne '' })
                if ($aValues.Count -gt 0) { $aSANParts += "${sType}: $($aValues -join ', ')" }
            }
        }
        [PSCustomObject]@{
            CAName = $_.CAName
            RequestID = $_.RequestID
            SubmittedWhen = $_.SubmittedWhen
            ResolvedWhen = $_.ResolvedWhen
            CommonName = $_.CommonName
            SAN = if ($aSANParts.Count) { $aSANParts -join '; ' } else { '-' }
            CertificateTemplate = $_.CertificateTemplate
            IssuedOn = $_.IssuedOn
            NotAfter = $_.NotAfter
            DaysRemaining = $_.DaysRemaining
            RevocationStatus = $_.RevocationStatus
            RevocationDetails = $_.RevocationDetails
            RequesterName = $_.RequesterName
            SerialNumber = $_.SerialNumber
            CertificateHash = $_.CertificateHash
            Certificate = $_.Certificate
        }
    })

    while ($true) {
        $oSelection = Select-CLIDialogObjectInArray -Objects $aRows `
            -SelectedColumns @(
                @{ n = 'CN'; e = { $_.CommonName } }
                @{ n = 'SAN'; e = { $_.SAN }; AutoWidth = $true }
                @{ n = 'Expires'; e = { $_.NotAfter } }
                @{ n = 'Days'; e = { $_.DaysRemaining } }
                @{ n = 'Status'; e = { $_.RevocationStatus } }
                @{ n = 'Template'; e = { $_.CertificateTemplate } }
            ) `
            -SelectHeaderMessage 'Certificates expiring soon: select one to view its details' `
            -OtherMenuItems @(
                New-CLIDialogButton -Text '&Generate CSV report' -Other -Object { 'ExportReport' }
                New-CLIDialogButton -Text '&Exit' -Exit
            ) -ItemsPerPage 10 -Space:$false -AllowBack -HeaderTextInSeparator

        if (Test-DialogAction $oSelection -Action 'Exit') { return $oSelection }
        if ($oSelection.PSTypeNames -and $oSelection.PSTypeNames[0] -eq 'DialogResult.Action.Other') {
            if ($oSelection.Value -eq 'ExportReport') {
                $sOutputDir = Get-ScriptDir -OutputDir
                New-Item -Path $sOutputDir -ItemType Directory -Force | Out-Null
                $sReportPath = Join-Path $sOutputDir ("ExpiringCertificates_{0}.csv" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
                $aRows | Select-Object CAName, CommonName, SAN, CertificateTemplate, IssuedOn, NotAfter, DaysRemaining, RevocationStatus, RevocationDetails, RequesterName, SerialNumber, RequestID, SubmittedWhen, ResolvedWhen, CertificateHash |
                    Export-Csv -Path $sReportPath -NoTypeInformation -Encoding utf8BOM -Delimiter ';'
                Write-Host "Report saved to: $sReportPath" -ForegroundColor Cyan
            }
            continue
        }

        if ($oSelection.PSTypeNames -and $oSelection.PSTypeNames[0] -eq 'DialogResult.Value') {
            $oDetailResult = Show-ExpiringCertificateDetails_CLI -CertificateRecord $oSelection.Value -OpenSSLPath $OpenSSLPath
            if (Test-DialogAction $oDetailResult -Action 'Exit') { return $oDetailResult }
            continue
        }
        return
    }
}
