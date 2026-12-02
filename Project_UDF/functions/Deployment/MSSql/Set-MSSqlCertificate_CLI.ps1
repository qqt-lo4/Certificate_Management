function Set-MSSqlCertificate_CLI {
    # Change (renew) the TLS certificate of a SQL Server instance. Only the certificate changes:
    # the encryption settings (ForceEncryption...) are left as they are.
    # SQL Server reads its certificate when the service starts: the certificate is prepared without
    # interruption, then the instance is restarted now or later, as the user chooses.
    # The work on the server is done by the PSSomeMSSqlThings module.
    # Returns a DialogResult.Action.Exit when the user chose Exit, nothing otherwise.
    $cSep = [System.ConsoleColor]::Blue
    $sFallbackSubject = "CN=SSL_Self_Signed_Fallback"

    # 1. Target server
    $sServerRegex = "(" + (Get-DNSRegex -FullLine) + ")|(" + (Get-IPRegex -FullLine) + ")"
    $hServerParams = @{
        Header           = "SQL Server computer to update"
        PropertyName     = "Server"
        ValidationMethod = $sServerRegex
        ErrorMessage     = "Please enter a valid server name or IP address"
        AllowCancel      = $true
    }
    if ($Global:MSSqlServer) { $hServerParams.DefaultValue = $Global:MSSqlServer }
    $oServer = Read-CLIDialogValidatedValue @hServerParams
    if (Test-DialogAction $oServer) { return }
    $sServer = ([string]$oServer.Value).Trim()
    $Global:MSSqlServer = $sServer

    # 2. Connect (reuse the RDS / PKI credential as a starting point, admins often use the same account)
    if ($Global:MSSqlSession -and ($Global:MSSqlSession.ComputerName -ne $sServer)) {
        Remove-PSSession -Session $Global:MSSqlSession -ErrorAction SilentlyContinue
        $Global:MSSqlSession = $null
    }
    $oCredential = if ($Global:MSSqlCredential) { $Global:MSSqlCredential } elseif ($Global:RDSCredential) { $Global:RDSCredential } else { $Global:PKICredential }
    $oConnect = Connect-CLIDialogPSSession -ComputerName $sServer -Credential $oCredential -Session $Global:MSSqlSession `
        -Message "Please provide administrator credentials to connect to" -AllowCancel
    if (Test-DialogAction $oConnect) { return }
    $Global:MSSqlCredential = $oConnect.Credential
    $Global:MSSqlSession = $oConnect.Session

    while ($true) {
        # 3. Instances, with the certificate configured and the one presented on the network
        Write-Host "Reading SQL Server instances on $sServer ..." -ForegroundColor Cyan
        $aInstances = try {
            @(Get-MSSqlInstance -Session $Global:MSSqlSession -ErrorAction Stop)
        } catch {
            Write-Host "Unable to read the SQL Server instances: $_" -ForegroundColor Red
            Write-Host ""
            return
        }
        if ($aInstances.Count -eq 0) {
            Write-Host "No SQL Server instance found on $sServer." -ForegroundColor Yellow
            Write-Host ""
            return
        }
        $aRows = foreach ($oInstance in $aInstances) {
            $oConfigured = if ($oInstance.CertificateRawData) {
                New-Object System.Security.Cryptography.X509Certificates.X509Certificate2(,[byte[]]@($oInstance.CertificateRawData))
            }
            $oPresented = $null
            if (($oInstance.ServiceState -eq "Running") -and $oInstance.TcpEnabled -and $oInstance.TcpPort) {
                $oPresented = try { Get-CertificateFromSqlServer -ComputerName $sServer -Port $oInstance.TcpPort -TimeoutSeconds 5 } catch { $null }
            }
            $sConfigured = if (-not $oInstance.CertificateThumbprint) {
                "(none)"
            } elseif (-not $oConfigured) {
                "MISSING from the store!"
            } else {
                "{0} (expires {1:yyyy-MM-dd})" -f $oConfigured.GetNameInfo("SimpleName", $false), $oConfigured.NotAfter
            }
            $sInUse = if (-not $oPresented) {
                "unknown"
            } elseif ($oPresented.Subject -eq $sFallbackSubject) {
                if ($oInstance.CertificateThumbprint) { "self-signed (restart pending)" } else { "self-signed" }
            } elseif ($oPresented.Thumbprint -eq $oInstance.CertificateThumbprint) {
                "configured one"
            } else {
                "{0} (restart pending)" -f $oPresented.GetNameInfo("SimpleName", $false)
            }
            [pscustomobject]@{
                Instance   = $oInstance.InstanceName
                State      = $oInstance.ServiceState
                Port       = if ($oInstance.TcpPort) { $oInstance.TcpPort } else { "" }
                Configured = $sConfigured
                InUse      = $sInUse
                Info       = $oInstance
                ConfiguredCertificate = $oConfigured
                PresentedCertificate  = $oPresented
            }
        }

        # 4. Instance to update
        $oSel = Select-CLIDialogObjectInArray -Objects @($aRows) `
            -SelectedColumns @(
                @{ l = "Instance"; e = { $_.Instance } }, @{ l = "State"; e = { $_.State } }, @{ l = "Port"; e = { $_.Port } },
                @{ l = "Configured certificate"; e = { $_.Configured } }, @{ l = "Presented on the network"; e = { $_.InUse } }
            ) `
            -SelectHeaderMessage "Which instance of $sServer do you want to update?" `
            -OtherMenuItems @(
                New-CLIDialogButton -Text "&Back" -Back
                New-CLIDialogButton -Text "&Exit" -Exit
            ) `
            -FooterMessage "" -SeparatorColor $cSep -HeaderTextInSeparator -Space -DontShowPageNumberWhenOnlyOnePage
        if (Test-DialogAction $oSel -Action "Exit") { return $oSel }
        if (Test-DialogAction $oSel) { return }
        $oRow = $oSel.Value
        $oInstance = $oRow.Info

        Write-Host ""
        Write-Host ("---- Instance {0} on {1} ----" -f $oInstance.InstanceName, $sServer) -ForegroundColor Blue
        Write-Host ("Version`t`t: {0} ({1})" -f $oInstance.Version, $oInstance.Edition)
        Write-Host ("Service`t`t: {0} ({1}), account {2}" -f $oInstance.ServiceName, $oInstance.ServiceState, $oInstance.ServiceAccount)
        Write-Host ("Encryption`t: {0} (not changed by this tool)" -f $(if ($oInstance.ForceEncryption) { "forced" } else { "not forced" }))
        Write-Host ("Configured`t: {0}" -f $oRow.Configured)
        Write-Host ("Presented`t: {0}" -f $oRow.InUse)
        Write-Host ""
        if ($oInstance.CertificateThumbprint -and -not $oRow.ConfiguredCertificate) {
            Write-Host "Warning: the configured certificate ($($oInstance.CertificateThumbprint)) is not in the store: the instance will not start at its next restart." -ForegroundColor Yellow
            Write-Host ""
        }

        # 5. Certificate to deploy: renewal, new request or existing PFX. The current certificate is
        #    the configured one, else the one presented (unless self-generated by SQL Server)
        $oCurrent = if ($oRow.ConfiguredCertificate) {
            $oRow.ConfiguredCertificate
        } elseif ($oRow.PresentedCertificate -and ($oRow.PresentedCertificate.Subject -ne $sFallbackSubject)) {
            $oRow.PresentedCertificate
        }
        $oPfx = Get-DeploymentPfx_CLI -ServerName $sServer -CurrentCertificate $oCurrent -OpenSSLPath $OpenSSLPath
        if (-not $oPfx) { continue }

        # 6. Checks
        Write-DeploymentCertificateCheck -Certificate $oPfx.Certificate -ServerName $sServer -CheckServerAuthentication `
            -ChainHint "Clients that validate the server certificate (TrustServerCertificate=False) will refuse the connection."

        # 7. Choose the private-key export policy (non-exportable by default)
        $bExportPrivateKey = (Invoke-YesNoCLIDialog -YN -Vertical -Recommended No `
            -Message "Allow exporting this private key from the SQL Server certificate store?" `
            -YesButtonText "&Allow export" -NoButtonText "&Keep non-exportable") -eq "Yes"

        # 8. Prepare the certificate (no interruption)
        $sConfirm = Invoke-YesNoCLIDialog -YN -Vertical `
            -Message "Prepare this certificate for instance $($oInstance.InstanceName) on $sServer ? The instance is not restarted at this step." `
            -YesButtonText "&Yes, prepare it" -NoButtonText "&No, cancel"
        if ($sConfirm -ne "Yes") { continue }
        Write-Host "Preparing the certificate on $sServer ..." -ForegroundColor Cyan
        $oResult = try {
            Set-MSSqlCertificate -Session $Global:MSSqlSession -InstanceName $oInstance.InstanceName `
                -PfxPath $oPfx.PfxPath -Password $oPfx.Password -Exportable:$bExportPrivateKey -ErrorAction Stop
        } catch {
            [pscustomobject]@{ Success = $false; Error = "$_"; Warnings = @() }
        }
        foreach ($sWarning in $oResult.Warnings) { Write-Host "Warning: $sWarning" -ForegroundColor Yellow }
        if (-not $oResult.Success) {
            Write-Host "The certificate could not be prepared: $($oResult.Error)" -ForegroundColor Red
            Write-Host "The configuration of the instance has not been changed." -ForegroundColor Red
            Write-Host ""
            return
        }
        $sKeyAccess = switch ($oResult.KeyAccess) {
            "Granted"        { "read access granted to $($oResult.ServiceAccount)" }
            "AlreadyGranted" { "$($oResult.ServiceAccount) already had read access" }
            "NotNeeded"      { "not needed ($($oResult.ServiceAccount))" }
            default          { "$($oResult.KeyAccess)" }
        }
        Write-Host "  [OK] Certificate imported in LocalMachine\My ($($oResult.KeyStorage) key)" -ForegroundColor Green
        $sExportStatus = if ($oResult.KeyExportable) { "allowed" } else { "disabled" }
        Write-Host "  [OK] Private-key export: $sExportStatus" -ForegroundColor Green
        Write-Host "  [OK] Private key: $sKeyAccess" -ForegroundColor Green
        Write-Host "  [OK] Instance configured with $($oResult.Thumbprint)" -ForegroundColor Green
        Write-Host ""

        # 8. Restart now or later
        $sRestart = Invoke-YesNoCLIDialog -YN -Vertical `
            -Message "SQL Server uses the new certificate after a restart of the instance. Restart $($oInstance.ServiceName) now?" `
            -YesButtonText "&Restart now (connections will be cut)" -NoButtonText "&Later (at the next restart of the service)"
        if ($sRestart -ne "Yes") {
            Write-Host "The instance keeps its current certificate until $($oInstance.ServiceName) restarts." -ForegroundColor Yellow
            Write-Host ""
            return
        }
        Write-Host "Restarting $($oInstance.ServiceName) on $sServer ..." -ForegroundColor Cyan
        $oRestart = Restart-MSSqlInstance -Session $Global:MSSqlSession -InstanceName $oInstance.InstanceName
        if (-not $oRestart.Success) {
            Write-Host "The restart failed: $($oRestart.Error) (service state: $($oRestart.ServiceState))" -ForegroundColor Red
            Write-Host "Check the SQL Server ERRORLOG on $sServer." -ForegroundColor Red
            Write-Host ""
            return
        }
        $sDependents = if ($oRestart.DependentServices) { " (also restarted: $($oRestart.DependentServices -join ', '))" } else { "" }
        Write-Host "  [OK] $($oInstance.ServiceName) restarted$sDependents" -ForegroundColor Green

        # 9. Check the certificate now presented on the network (the instance may take a few seconds to listen)
        if ($oInstance.TcpEnabled -and $oInstance.TcpPort) {
            $oNow = $null
            for ($i = 0; ($i -lt 6) -and -not $oNow; $i++) {
                if ($i -gt 0) { Start-Sleep -Seconds 5 }
                $oNow = try { Get-CertificateFromSqlServer -ComputerName $sServer -Port $oInstance.TcpPort -TimeoutSeconds 5 } catch { $null }
            }
            if (-not $oNow) {
                Write-Host "Unable to read the certificate now presented on port $($oInstance.TcpPort)." -ForegroundColor Yellow
            } elseif ($oNow.Thumbprint -eq $oResult.Thumbprint) {
                Write-Host "  [OK] The instance now presents the new certificate." -ForegroundColor Green
            } else {
                Write-Host "Warning: the instance presents $($oNow.Subject) ($($oNow.Thumbprint)), not the new certificate. Check the SQL Server ERRORLOG." -ForegroundColor Yellow
            }
        }
        Write-Host ""
        return
    }
}
