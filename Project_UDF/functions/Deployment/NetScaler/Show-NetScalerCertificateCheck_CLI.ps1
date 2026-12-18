function Show-NetScalerCertificateCheck_CLI {
    $oInput = Read-CLIDialogValidatedValue -Header "NetScaler management URL (HTTPS)" `
        -PropertyName "URL" -ValidationMethod { param($v) return ($v.Trim().Length -gt 0) } `
        -ErrorMessage "URL cannot be empty" -AllowCancel
    if ($null -eq $oInput -or ($oInput.PSTypeNames -and $oInput.PSTypeNames[0] -like "DialogResult.Action.*")) { return }
    $sManagementInput = if ($oInput.PSTypeNames -and $oInput.PSTypeNames[0] -eq "DialogResult.Value") { [string]$oInput.Value } else { [string]$oInput }
    $sManagementInput = $sManagementInput.Trim().TrimEnd('/')
    if ($sManagementInput -notmatch '^https://') { $sManagementInput = "https://$sManagementInput" }

    $oCredential = Read-CLIDialogCredential -Credential $Global:NetScalerCredential `
        -Message "NetScaler Nitro API credentials" -AddCancel
    if ($null -eq $oCredential) { return }
    $Global:NetScalerCredential = $oCredential

    $oNitroSession = $null
    try {
        $oNitroSession = Connect-NetScalerNitroSession -ManagementUri $sManagementInput -Credential $oCredential
        $aEndpoints = @(Get-NetScalerSSLEndpoint -Session $oNitroSession)
    } catch {
        Write-Warning "Could not discover SSL virtual servers from NetScaler: $_"
        return
    } finally {
        if ($oNitroSession) { Disconnect-NetScalerNitroSession -Session $oNitroSession }
    }
    if ($aEndpoints.Count -eq 0) {
        Write-Host "No SSL/SSL_TCP virtual servers were discovered." -ForegroundColor Yellow
        return
    }

    $hCertificatesByThumbprint = @{}
    $aChecks = @()
    foreach ($oEndpoint in $aEndpoints) {
        $oCertificate = $null
        $oCertificateInfo = $null
        $sStatus = 'Unavailable'
        try {
            $oEndpointUri = New-Object System.UriBuilder('https', [string]$oEndpoint.HostName, [int]$oEndpoint.Port)
            $oCertificate = Get-CertificateFromUrl -Url $oEndpointUri.Uri.AbsoluteUri -TimeoutSeconds 10
            if ($oCertificate -isnot [System.Security.Cryptography.X509Certificates.X509Certificate2]) {
                throw "TLS probe returned '$($oCertificate.GetType().FullName)' instead of X509Certificate2."
            }

            $sThumbprint = ([string]$oCertificate.Thumbprint).Trim().ToUpperInvariant()
            if ($sThumbprint -and $hCertificatesByThumbprint.ContainsKey($sThumbprint)) {
                $oCertificate.Dispose()
                $oCertificateInfo = $hCertificatesByThumbprint[$sThumbprint]
            } else {
                $aSANEntries = @(Get-CertificateSAN -Certificate $oCertificate -AsList)
                $sSAN = if ($aSANEntries.Count -gt 0) {
                    (@($aSANEntries | ForEach-Object { "{0}: {1}" -f $_.Type, $_.Value }) -join '; ')
                } else { '-' }
                $oTemplate = Get-CertificateTemplate -Certificate $oCertificate
                $oCertificateInfo = [PSCustomObject]@{
                    Certificate = $oCertificate
                    Subject = $oCertificate.Subject
                    Issuer = $oCertificate.Issuer
                    Thumbprint = $oCertificate.Thumbprint
                    SerialNumber = $oCertificate.SerialNumber
                    NotBefore = $oCertificate.NotBefore
                    NotAfter = $oCertificate.NotAfter
                    CertificateTemplate = if ($oTemplate.Name) { $oTemplate.Name } elseif ($oTemplate.OID) { $oTemplate.OID } else { '-' }
                    SAN = $sSAN
                }
                if ($sThumbprint) { $hCertificatesByThumbprint[$sThumbprint] = $oCertificateInfo }
            }
            $sStatus = if ($oCertificateInfo.NotAfter -le (Get-Date)) { 'Expired' } else { 'Presented' }
        } catch {
            Write-Verbose "TLS probe failed for $($oEndpoint.HostName):$($oEndpoint.Port): $_"
            if ($oCertificate -is [System.Security.Cryptography.X509Certificates.X509Certificate2] -and
                -not ($hCertificatesByThumbprint.Values.Certificate -contains $oCertificate)) {
                $oCertificate.Dispose()
            }
        }

        $aChecks += [PSCustomObject]@{
            HostName = $oEndpoint.HostName
            Port = $oEndpoint.Port
            VirtualServer = $oEndpoint.VirtualServer
            Type = $oEndpoint.VirtualServerType
            Source = $oEndpoint.DiscoverySource
            Status = $sStatus
            CertificateSubject = if ($oCertificateInfo) { $oCertificateInfo.Subject } else { '-' }
            Issuer = if ($oCertificateInfo) { $oCertificateInfo.Issuer } else { '-' }
            Thumbprint = if ($oCertificateInfo) { $oCertificateInfo.Thumbprint } else { '-' }
            SerialNumber = if ($oCertificateInfo) { $oCertificateInfo.SerialNumber } else { '-' }
            SAN = if ($oCertificateInfo) { $oCertificateInfo.SAN } else { '-' }
            CertificateTemplate = if ($oCertificateInfo) { $oCertificateInfo.CertificateTemplate } else { '-' }
            NotBefore = if ($oCertificateInfo) { $oCertificateInfo.NotBefore } else { $null }
            NotAfter = if ($oCertificateInfo) { $oCertificateInfo.NotAfter } else { $null }
        }
    }

    try {
        while ($true) {
            $oSelection = Select-CLIDialogObjectInArray -Objects $aChecks `
                -SelectedColumns @('HostName', 'Port', 'VirtualServer', 'Type', 'Status', @{ n = 'SAN'; e = { $_.SAN }; AutoWidth = $true }, 'CertificateTemplate', 'NotAfter') `
                -SelectHeaderMessage 'NetScaler HTTPS certificates discovered from the ADC' `
                -OtherMenuItems @(
                    New-CLIDialogButton -Text '&Generate CSV report' -Other -Object { 'ExportReport' }
                    New-CLIDialogButton -Text '&Exit' -Exit
                ) -ItemsPerPage 10 -Space:$false -AllowBack

            if ($oSelection.PSTypeNames -and $oSelection.PSTypeNames[0] -eq 'DialogResult.Action.Other') {
                if ($oSelection.Value -eq 'ExportReport') {
                    $sOutputDir = Get-ScriptDir -OutputDir
                    New-Item -Path $sOutputDir -ItemType Directory -Force | Out-Null
                    $sReportPath = Join-Path $sOutputDir ("NetScalerCertificates_{0}.csv" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
                    $aChecks | Select-Object HostName, Port, VirtualServer, Type, Source, Status, CertificateSubject, Issuer, Thumbprint, SerialNumber, SAN, CertificateTemplate, NotBefore, NotAfter |
                        Export-Csv -Path $sReportPath -NoTypeInformation -Encoding utf8BOM -Delimiter ';'
                    Write-Host "Report saved to: $sReportPath" -ForegroundColor Cyan
                }
                continue
            }
            if ($oSelection.PSTypeNames -and $oSelection.PSTypeNames[0] -eq 'DialogResult.Value') {
                if ($oSelection.Value.Thumbprint -eq '-') {
                    Write-Warning "No certificate was obtained from $($oSelection.Value.HostName):$($oSelection.Value.Port)."
                    continue
                }
                $oEndpointUri = New-Object System.UriBuilder('https', [string]$oSelection.Value.HostName, [int]$oSelection.Value.Port)
                $oViewResult = Show-CertificateSource_CLI -Source $oEndpointUri.Uri.AbsoluteUri -OpenSSLPath $OpenSSLPath
                if (Test-DialogAction $oViewResult -Action 'Exit') { return $oViewResult }
                continue
            }
            return
        }
    } finally {
        foreach ($oInfo in $hCertificatesByThumbprint.Values) {
            if ($oInfo.Certificate -is [System.Security.Cryptography.X509Certificates.X509Certificate2]) { $oInfo.Certificate.Dispose() }
        }
    }
}
