function Wait-EPOConsoleCertificate {
    # Polls the certificate presented by the ePO console until it is the expected one: Tomcat takes
    # one to several minutes to listen again after the service restart. Returns the thumbprint seen
    # last (or $null when the console never answered).
    Param(
        [Parameter(Mandatory)]
        [string]$Url,
        [Parameter(Mandatory)]
        [string]$Thumbprint,
        [int]$TimeoutSec = 600
    )
    $oWatch = [System.Diagnostics.Stopwatch]::StartNew()
    $sSeen = $null
    while ($oWatch.Elapsed.TotalSeconds -lt $TimeoutSec) {
        $oPresented = $null
        try { $oPresented = Get-CertificateFromUrl -Url $Url -TimeoutSeconds 5 -ErrorAction Stop } catch { $oPresented = $null }
        if ($oPresented) {
            $sSeen = $oPresented.Thumbprint
            $oPresented.Dispose()
            if ($sSeen -eq $Thumbprint) { Write-Host ""; return $sSeen }
        }
        Write-Host "." -NoNewline -ForegroundColor DarkGray
        Start-Sleep -Seconds 10
    }
    Write-Host ""
    return $sSeen
}

function Set-EPOCertificate_CLI {
    # Replaces the certificate of the Trellix ePO console (HTTPS, port 8443 by default) through the
    # keystore of its Tomcat, without the console page "Server Certificate": the private key goes
    # from the PFX to Server\keystore\server.keystore with the keytool of ePO, on the server (the
    # PKCS#1 key file of the console page is not needed). The previous keystore is saved beside it;
    # when the console does not present the new certificate after the restart, it is put back.
    # A backup can also be restored from this menu. The work on the server is done by the
    # PSSomeTrellixThings module.
    Param([string]$OpenSSLPath)

    # 1. Target server
    $sServerRegex = "(" + (Get-DNSRegex -FullLine) + ")|(" + (Get-IPRegex -FullLine) + ")"
    $hServerParams = @{
        Header           = "Trellix ePO server to update"
        PropertyName     = "Server"
        ValidationMethod = $sServerRegex
        ErrorMessage     = "Please enter a valid server name or IP address"
        AllowCancel      = $true
    }
    if ($Global:EPOServer) { $hServerParams.DefaultValue = $Global:EPOServer }
    $oServer = Read-CLIDialogValidatedValue @hServerParams
    if (Test-DialogAction $oServer) { return }
    $sServer = ([string]$oServer.Value).Trim()
    $Global:EPOServer = $sServer

    # 2. Connection (the credential of the other deployments is a starting point)
    if ($Global:EPOSession -and ($Global:EPOSession.ComputerName -ne $sServer)) {
        Remove-PSSession -Session $Global:EPOSession -ErrorAction SilentlyContinue
        $Global:EPOSession = $null
    }
    $oCredential = if ($Global:EPOCredential) { $Global:EPOCredential } elseif ($Global:MSSqlCredential) { $Global:MSSqlCredential } elseif ($Global:RDSCredential) { $Global:RDSCredential } else { $Global:PKICredential }
    $oConnect = Connect-CLIDialogPSSession -ComputerName $sServer -Credential $oCredential -Session $Global:EPOSession `
        -Message "Please provide administrator credentials to connect to" -AllowCancel
    if (Test-DialogAction $oConnect) { return }
    $Global:EPOCredential = $oConnect.Credential
    $Global:EPOSession = $oConnect.Session

    $oConsole = $null
    $oDeployment = $null
    try {
        # 3. Current configuration of the console
        Write-Host "Reading the ePO console configuration on $sServer ..." -ForegroundColor Cyan
        try {
            $oConsole = Get-EPOConsoleCertificate -Session $Global:EPOSession -ErrorAction Stop
        } catch {
            Write-Host "Unable to read the ePO console configuration: $_" -ForegroundColor Red
            Write-Host ""
            return
        }
        $sUrl = "https://${sServer}:$($oConsole.Port)"
        $oPresented = $null
        try { $oPresented = Get-CertificateFromUrl -Url $sUrl -TimeoutSeconds 10 -ErrorAction Stop } catch { $oPresented = $null }
        $oKeystoreCert = $oConsole.Certificate
        Write-Host ""
        Write-Host "------------------------ ePO console certificate ------------------------" -ForegroundColor Blue
        [pscustomobject][ordered]@{
            Console       = $sUrl
            Keystore      = "$($oConsole.KeystorePath) ($($oConsole.KeystoreType), alias $($oConsole.KeyAlias))"
            Certificate   = if ($oKeystoreCert) { $oKeystoreCert.Subject } else { "(none)" }
            Issuer        = if ($oKeystoreCert) { $oKeystoreCert.Issuer } else { "" }
            Expires       = if ($oKeystoreCert) { "$($oKeystoreCert.NotAfter)" } else { "" }
            Thumbprint    = if ($oKeystoreCert) { $oKeystoreCert.Thumbprint } else { "" }
            Presented     = if (-not $oPresented) { "(console not reachable from this computer)" } elseif ($oKeystoreCert -and $oPresented.Thumbprint -eq $oKeystoreCert.Thumbprint) { "same certificate" } else { "$($oPresented.Subject) ($($oPresented.Thumbprint)): restart pending?" }
            Service       = "$($oConsole.ServiceName) ($($oConsole.ServiceState))"
            'ePO Java'    = $oConsole.JavaVersion
            Backups       = @($oConsole.Backups).Count
        } | Format-ListCustom -PropertiesColor Green
        Write-Host "-------------------------------------------------------------------------" -ForegroundColor Blue
        if ($oPresented) { $oPresented.Dispose() }
        if (-not $oConsole.ServiceName) {
            Write-Host "The ePO Application Server service (Tomcat) was not found on $sServer." -ForegroundColor Red
            Write-Host ""
            return
        }

        # 4. Deploy a new certificate, or restore a backup
        $sAction = "Deploy"
        if (@($oConsole.Backups).Count -gt 0) {
            $sChoice = Invoke-YesNoCLIDialog -YNC -Vertical -Recommended Yes `
                -Message "Deploy a new certificate, or put back a previous one?" `
                -YesButtonText "&Deploy a new certificate" -NoButtonText "&Restore a backup" -CancelButtonText "&Cancel"
            if ($sChoice -eq "No") { $sAction = "Restore" } elseif ($sChoice -ne "Yes") { return }
        }

        if ($sAction -eq "Restore") {
            $oSelection = Select-CLIDialogObjectInArray -Objects @($oConsole.Backups) -SelectedColumns Name, LastWriteTime `
                -SelectHeaderMessage "Backup to put back on $sServer" -AllowBack -SeparatorColor Blue
            if (-not $oSelection -or (Test-DialogAction $oSelection) -or -not $oSelection.Value) { return }
            $oBackup = $oSelection.Value
            $sConfirm = Invoke-YesNoCLIDialog -YN -Vertical -Recommended No `
                -Message "Put back $($oBackup.Name) and restart $($oConsole.ServiceName)? The console is unavailable for a few minutes; the agents are not affected." `
                -YesButtonText "&Restore and restart" -NoButtonText "&Cancel"
            if ($sConfirm -ne "Yes") { return }
            $oRestore = Restore-EPOConsoleCertificate -Session $Global:EPOSession -BackupPath $oBackup.Path
            if (-not $oRestore.Success) {
                Write-Host "The backup could not be restored: $($oRestore.Error)" -ForegroundColor Red
                Write-Host ""
                return
            }
            Write-Host "  [OK] $($oBackup.Name) put back ($($oRestore.Thumbprint))" -ForegroundColor Green
            Write-Host "Restarting $($oConsole.ServiceName) on $sServer ..." -ForegroundColor Cyan
            $oRestart = Restart-EPOApplicationServer -Session $Global:EPOSession
            if (-not $oRestart.Success) {
                Write-Host "The restart failed: $($oRestart.Error) (service state: $($oRestart.ServiceState))" -ForegroundColor Red
                Write-Host ""
                return
            }
            Write-Host "Waiting for the console (up to 10 minutes)" -NoNewline -ForegroundColor Cyan
            $sSeen = Wait-EPOConsoleCertificate -Url $sUrl -Thumbprint $oRestore.Thumbprint
            if ($sSeen -eq $oRestore.Thumbprint) {
                Write-Host "  [OK] The console presents the restored certificate." -ForegroundColor Green
            } else {
                Write-Host "The console does not present the restored certificate yet (seen: $(if ($sSeen) { $sSeen } else { 'no answer' })). Check the ePO server." -ForegroundColor Yellow
            }
            Write-Host ""
            return
        }

        # 5. Certificate to deploy (an internal Orion certificate is not renewed through the PKI)
        $oCurrent = if ($oKeystoreCert -and $oKeystoreCert.Issuer -notmatch 'CN=Orion_CA') { $oKeystoreCert }
        $oDeployment = Get-DeploymentPfx_CLI -ServerName $sServer -CurrentCertificate $oCurrent -OpenSSLPath $OpenSSLPath
        if (-not $oDeployment) { return }
        $oNewCert = $oDeployment.Certificate
        if ($oConsole.KeyType -eq "RSA" -and $oNewCert.PublicKey.Oid.Value -ne "1.2.840.113549.1.1.1") {
            Write-Host "The ePO console is configured for an RSA key; this certificate has a $($oNewCert.PublicKey.Oid.FriendlyName) key. Nothing has been changed." -ForegroundColor Red
            Write-Host ""
            return
        }
        Write-DeploymentCertificateCheck -Certificate $oNewCert -ServerName $sServer -CheckServerAuthentication `
            -ChainHint "Browsers trust the ePO console only when they trust the issuing CA."

        # 6. Confirmation, then the keystore is prepared (the console keeps its certificate until the restart)
        $hConfirmation = [ordered]@{
            Server      = $sServer
            Console     = $sUrl
            Keystore    = $oConsole.KeystorePath
            Current     = if ($oKeystoreCert) { "$($oKeystoreCert.Subject) (expires $($oKeystoreCert.NotAfter))" } else { "(none)" }
            New         = "$($oNewCert.Subject) (expires $($oNewCert.NotAfter))"
            Thumbprint  = $oNewCert.Thumbprint
            Backup      = "$([IO.Path]::GetFileName($oConsole.KeystorePath)).<date>.bak, beside it"
        }
        $sConfirm = Invoke-YesNoCLIDialog -YN -Vertical -Recommended No -InputObject $hConfirmation `
            -InputObjectHeader "ePO console certificate" `
            -Message "Replace the certificate of the ePO console on ${sServer}? The service is not restarted at this step." `
            -YesButtonText "&Replace the certificate" -NoButtonText "&Cancel"
        if ($sConfirm -ne "Yes") { return }
        Write-Host "Preparing the keystore on $sServer ..." -ForegroundColor Cyan
        $oResult = try {
            Set-EPOConsoleCertificate -Session $Global:EPOSession -PfxPath $oDeployment.PfxPath -Password $oDeployment.Password -ErrorAction Stop
        } catch {
            [pscustomobject]@{ Success = $false; Error = "$_" }
        }
        if (-not $oResult.Success) {
            Write-Host "The certificate could not be prepared: $($oResult.Error)" -ForegroundColor Red
            Write-Host "The keystore of the console has not been changed." -ForegroundColor Red
            Write-Host ""
            return
        }
        Write-Host "  [OK] Key and certificate imported under the alias $($oResult.KeyAlias) (chain of $($oResult.ChainLength) certificate(s))" -ForegroundColor Green
        Write-Host "  [OK] Previous keystore saved: $($oResult.BackupPath)" -ForegroundColor Green
        if ($oResult.ChainLength -eq 1 -and $oNewCert.Subject -ne $oNewCert.Issuer) {
            Write-Host "Warning: the PFX holds no intermediate certificate: browsers that do not already know the issuing CA may not build the chain." -ForegroundColor Yellow
        }

        # 7. Restart now or later
        $sRestart = Invoke-YesNoCLIDialog -YN -Vertical `
            -Message "The console uses the new certificate after a restart of $($oConsole.ServiceName). Restart it now? The console is unavailable for a few minutes; the agents are not affected." `
            -YesButtonText "&Restart now" -NoButtonText "&Later (at the next restart of the service)"
        if ($sRestart -ne "Yes") {
            Write-Host "The console keeps its current certificate until $($oConsole.ServiceName) restarts. Backup: $($oResult.BackupPath)" -ForegroundColor Yellow
            Write-Host ""
            return
        }
        Write-Host "Restarting $($oConsole.ServiceName) on $sServer ..." -ForegroundColor Cyan
        $oRestart = Restart-EPOApplicationServer -Session $Global:EPOSession
        if (-not $oRestart.Success) {
            Write-Host "The restart failed: $($oRestart.Error) (service state: $($oRestart.ServiceState))" -ForegroundColor Red
            Write-Host "Backup of the previous keystore: $($oResult.BackupPath)" -ForegroundColor Yellow
            Write-Host ""
            return
        }
        Write-Host "  [OK] $($oConsole.ServiceName) restarted" -ForegroundColor Green

        # 8. Check the certificate presented by the console; put the previous one back when it does not come
        Write-Host "Waiting for the console (up to 10 minutes)" -NoNewline -ForegroundColor Cyan
        $sSeen = Wait-EPOConsoleCertificate -Url $sUrl -Thumbprint $oResult.Thumbprint
        if ($sSeen -eq $oResult.Thumbprint) {
            Write-Host "  [OK] The ePO console now presents the new certificate." -ForegroundColor Green
            Write-Host ""
            return
        }
        $sProblem = if ($sSeen) { "presents $sSeen" } else { "does not answer" }
        Write-Host "The console $sProblem instead of the new certificate: the previous keystore is put back." -ForegroundColor Red
        $oRestore = Restore-EPOConsoleCertificate -Session $Global:EPOSession -BackupPath $oResult.BackupPath
        if (-not $oRestore.Success) {
            Write-Host "The previous keystore could not be put back: $($oRestore.Error). Restore $($oResult.BackupPath) as $($oConsole.KeystorePath) by hand." -ForegroundColor Red
            Write-Host ""
            return
        }
        $oRestart = Restart-EPOApplicationServer -Session $Global:EPOSession
        if (-not $oRestart.Success) {
            Write-Host "The previous keystore is back but the restart failed: $($oRestart.Error). Restart $($oConsole.ServiceName) by hand." -ForegroundColor Red
            Write-Host ""
            return
        }
        Write-Host "Waiting for the console (up to 10 minutes)" -NoNewline -ForegroundColor Cyan
        $sBack = Wait-EPOConsoleCertificate -Url $sUrl -Thumbprint $oRestore.Thumbprint
        if ($sBack -eq $oRestore.Thumbprint) {
            Write-Host "  [OK] The console presents its previous certificate again. Check the Tomcat logs of $sServer (Server\logs) for the cause." -ForegroundColor Yellow
        } else {
            Write-Host "The console does not answer with its previous certificate either. Check the ePO server (Server\logs)." -ForegroundColor Red
        }
        Write-Host ""
    } finally {
        if ($oDeployment -and $oDeployment.Certificate) { $oDeployment.Certificate.Dispose() }
        if ($oConsole -and $oConsole.Certificate) { $oConsole.Certificate.Dispose() }
    }
}
