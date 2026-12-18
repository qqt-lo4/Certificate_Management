function Show-SqlCmsCertificates_CLI {
    Param(
        [switch]$ExpiringOnly
    )
    $sReportTitle = if ($ExpiringOnly) { 'SQL Server certificates expiring soon' } else { 'SQL Server certificates' }
    $iDaysAhead = 30
    if (-not [int]::TryParse([string]$ScriptConfig.ReportDaysAhead, [ref]$iDaysAhead) -or $iDaysAhead -lt 1) { $iDaysAhead = 30 }
    $hReportProperties = [ordered]@{
        SqlCmsServer = @{ Text = [string]$ScriptConfig.SqlCmsServer }
        SqlCertificateTemplate = @{ Text = [string]$ScriptConfig.SqlCertificateTemplate }
    }
    # The expiration window only makes sense for the expiring-soon report
    if ($ExpiringOnly) {
        $hReportProperties.ReportDaysAhead = @{ Text = [string]$iDaysAhead; Regex = '^[0-9]+$' }
    }
    while ($true) {
        $oReportParameters = Read-CLIDialogHashtable -Properties $hReportProperties `
            -Header "$sReportTitle - CMS report parameters" -AllowCancel
        if ($null -eq $oReportParameters) { return }
        foreach ($sProperty in $hReportProperties.Keys) {
            $hReportProperties[$sProperty].Text = [string]$oReportParameters[$sProperty]
        }
        $sCmsServer = ([string]$oReportParameters.SqlCmsServer).Trim()
        if ([string]::IsNullOrWhiteSpace($sCmsServer)) {
            Write-Host "The CMS server is required." -ForegroundColor Red
            continue
        }
        # An empty template disables the template check
        $sExpectedTemplate = ([string]$oReportParameters.SqlCertificateTemplate).Trim()
        if ($ExpiringOnly -and (
            -not [int]::TryParse([string]$oReportParameters.ReportDaysAhead, [ref]$iDaysAhead) -or
            $iDaysAhead -lt 1 -or $iDaysAhead -gt 36500)) {
            Write-Host "ReportDaysAhead must be between 1 and 36500." -ForegroundColor Red
            continue
        }
        break
    }

    $oConnection = $null
    try {
        # The CMS certificate may itself be wrong (name mismatch, self-signed); only registration metadata is read
        $oConnection = Connect-SqlAdo -ServerInstance $sCmsServer -TrustServerCertificate
        $aServers = @(Get-SqlCmsServer -Connection $oConnection -Properties DnsHostName, DnsResolved, DnsError)
    } catch {
        Write-Warning "Could not list the CMS registered servers: $_"
        return
    } finally {
        if ($null -ne $oConnection) { $oConnection.Dispose() }
    }
    if ($aServers.Count -eq 0) {
        Write-Host "No registered server found in $sCmsServer." -ForegroundColor Yellow
        return
    }

    $aRows = [System.Collections.Generic.List[object]]::new()
    $iIndex = 0
    foreach ($oServer in $aServers) {
        $iIndex++
        Write-Progress -Activity "Checking SQL Server certificates" -Status $oServer.SqlInstance `
            -PercentComplete (($iIndex / $aServers.Count) * 100)

        $oCertificate = $null
        $iPort = 0
        $sStatus = $null
        $sError = $null
        if (-not $oServer.DnsResolved) {
            $sStatus = 'DnsFailed'
            $sError = $oServer.DnsError
        } else {
            # CMS names can be HOST, HOST\INSTANCE, HOST,PORT or HOST\INSTANCE,PORT
            $aParts = $oServer.SqlInstance -split '\\', 2
            $hParameters = @{ ComputerName = $oServer.DnsHostName; TimeoutSeconds = 5; TdsOnly = $true }
            $sInstanceName = if ($aParts.Count -gt 1) { $aParts[1] } else { '' }
            $sPortText = ''
            if ($sInstanceName -match '^(?<name>[^,]*),\s*(?<port>\d+)\s*$') {
                $sInstanceName = $Matches.name
                $sPortText = $Matches.port
            } elseif ($aParts[0] -match ',\s*(?<port>\d+)\s*$') {
                $sPortText = $Matches.port
            }
            if ($sPortText) { $hParameters.Port = [int]$sPortText }
            elseif ($sInstanceName.Trim()) { $hParameters.InstanceName = $sInstanceName.Trim() }
            $hParameters.ResolvedPort = [ref]$iPort
            try {
                $oCertificate = Get-CertificateFromSqlServer @hParameters -ErrorAction Stop
            } catch {
                $sStatus = 'Unreachable'
                $sError = $_.Exception.Message
            }
        }

        $iDays = $null
        $sTemplate = '-'
        $sSAN = '-'
        if ($null -ne $oCertificate) {
            $aSANEntries = @(Get-CertificateSAN -Certificate $oCertificate -AsList)
            if ($aSANEntries.Count -gt 0) {
                $sSAN = (@($aSANEntries | ForEach-Object { "{0}: {1}" -f $_.Type, $_.Value }) -join '; ')
            }
            $iDays = [int][math]::Floor(($oCertificate.NotAfter - [datetime]::Now).TotalDays)
            $aIssues = @()
            if ($iDays -lt 0) { $aIssues += 'Expired' }
            elseif ($ExpiringOnly -and $iDays -le $iDaysAhead) { $aIssues += 'Expiring' }
            # Includes the self-generated certificate SQL Server presents when none is configured
            if ($oCertificate.Subject -eq $oCertificate.Issuer) { $aIssues += 'SelfSigned' }

            $oTemplate = Get-CertificateTemplate -Certificate $oCertificate -WarningAction SilentlyContinue
            if ($oTemplate.Name) { $sTemplate = $oTemplate.Name } elseif ($oTemplate.OID) { $sTemplate = $oTemplate.OID }
            if ($sExpectedTemplate -and
                $sExpectedTemplate -ne $oTemplate.Name -and $sExpectedTemplate -ne $oTemplate.OID) {
                $aIssues += 'WrongTemplate'
            }
            $sStatus = if ($aIssues.Count) { $aIssues -join ', ' } else { 'OK' }
        }

        $aRows.Add([PSCustomObject]@{
            RegisteredName = $oServer.RegisteredName
            SqlInstance = $oServer.SqlInstance
            GroupName = $oServer.GroupName
            GroupPath = $oServer.GroupPath
            Description = $oServer.Description
            Port = if ($iPort -gt 0) { $iPort } else { $null }
            Subject = if ($oCertificate) { $oCertificate.Subject } else { '-' }
            SAN = $sSAN
            Issuer = if ($oCertificate) { $oCertificate.Issuer } else { '-' }
            NotAfter = if ($oCertificate) { $oCertificate.NotAfter } else { $null }
            DaysRemaining = $iDays
            Template = $sTemplate
            Status = $sStatus
            Error = $sError
            Certificate = $oCertificate
        })
    }
    Write-Progress -Activity "Checking SQL Server certificates" -Completed

    # Most urgent first: problems, then ascending remaining days
    $aRows = @($aRows | Sort-Object @{ e = {
        switch -Wildcard ($_.Status) {
            '*Expired*' { 0 }
            '*SelfSigned*' { 1 }
            '*WrongTemplate*' { 2 }
            '*Expiring*' { 3 }
            'Unreachable' { 4 }
            'DnsFailed' { 5 }
            default { 6 }
        }
    } }, @{ e = { if ($null -eq $_.DaysRemaining) { [int]::MaxValue } else { $_.DaysRemaining } } })

    if ($ExpiringOnly) {
        $aRows = @($aRows | Where-Object { $_.Status -match 'Expired|Expiring' })
        if ($aRows.Count -eq 0) {
            Write-Host "No SQL Server certificate expires within the next $iDaysAhead day(s)." -ForegroundColor Green
            return
        }
    }

    while ($true) {
        $oSelection = Select-CLIDialogObjectInArray -Objects $aRows `
            -SelectedColumns @(
                @{ n = 'Instance'; e = { $_.SqlInstance } }
                @{ n = 'Port'; e = { $_.Port } }
                @{ n = 'Subject'; e = { $_.Subject } }
                @{ n = 'SAN'; e = { $_.SAN }; AutoWidth = $true }
                @{ n = 'Expires'; e = { $_.NotAfter } }
                @{ n = 'Days'; e = { $_.DaysRemaining } }
                @{ n = 'Template'; e = { $_.Template } }
                @{ n = 'Status'; e = { $_.Status } }
            ) `
            -SelectHeaderMessage "$sReportTitle from CMS $sCmsServer ($($aRows.Count) instances): select one to view its details" `
            -OtherMenuItems @(
                New-CLIDialogButton -Text '&Generate CSV report' -Other -Object { 'ExportReport' }
                New-CLIDialogButton -Text '&Exit' -Exit
            ) -ItemsPerPage 10 -Space:$false -AllowBack -HeaderTextInSeparator

        if (Test-DialogAction $oSelection -Action 'Exit') { return $oSelection }
        if ($oSelection.PSTypeNames -and $oSelection.PSTypeNames[0] -eq 'DialogResult.Action.Other') {
            if ($oSelection.Value -eq 'ExportReport') {
                $sOutputDir = Get-ScriptDir -OutputDir
                New-Item -Path $sOutputDir -ItemType Directory -Force | Out-Null
                $sReportPath = Join-Path $sOutputDir ("{0}_{1}.csv" -f $(if ($ExpiringOnly) { 'SqlCmsExpiringCertificates' } else { 'SqlCmsCertificates' }), (Get-Date -Format 'yyyyMMdd-HHmmss'))
                $aRows | Select-Object RegisteredName, SqlInstance, GroupName, GroupPath, Description, Port, Subject, SAN, Issuer, NotAfter, DaysRemaining, Template, Status, Error |
                    Export-Csv -Path $sReportPath -NoTypeInformation -Encoding utf8BOM -Delimiter ';'
                Write-Host "Report saved to: $sReportPath" -ForegroundColor Cyan
            }
            continue
        }

        if ($oSelection.PSTypeNames -and $oSelection.PSTypeNames[0] -eq 'DialogResult.Value') {
            $oRow = $oSelection.Value
            if ($null -ne $oRow.Certificate) {
                Write-CertificateToHost -Certificate $oRow.Certificate -SkipChainCheck
            } else {
                Write-Host "$($oRow.SqlInstance): $($oRow.Status) - $($oRow.Error)" -ForegroundColor Yellow
            }

            # Keeps the details readable on a small window before the table is redrawn
            Invoke-Pause
            continue
        }
        return
    }
}
