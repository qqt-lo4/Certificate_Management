function Push-CertificateToRemoteMachine_CLI {
    # Imports a certificate into the target's LocalMachine\My store without configuring an application.
    # The private key is always imported as non-exportable and read access is granted to the entered identities.
    $sServerRegex = "(" + (Get-DNSRegex -FullLine) + ")|(" + (Get-IPRegex -FullLine) + ")"
    $hServerParams = @{
        Header           = "Computer to receive the certificate"
        PropertyName     = "Computer"
        ValidationMethod = $sServerRegex
        ErrorMessage     = "Please enter a valid computer name or IP address"
        AllowCancel      = $true
    }
    if ($Global:CertificatePushServer) { $hServerParams.DefaultValue = $Global:CertificatePushServer }
    $oServer = Read-CLIDialogValidatedValue @hServerParams
    if (Test-DialogAction $oServer) { return }
    $sServer = ([string]$oServer.Value).Trim()
    $Global:CertificatePushServer = $sServer

    if ($Global:CertificatePushSession -and ($Global:CertificatePushSession.ComputerName -ne $sServer)) {
        Remove-PSSession -Session $Global:CertificatePushSession -ErrorAction SilentlyContinue
        $Global:CertificatePushSession = $null
    }
    $oCredential = if ($Global:CertificatePushCredential) {
        $Global:CertificatePushCredential
    } elseif ($Global:MSSqlCredential) {
        $Global:MSSqlCredential
    } elseif ($Global:RDSCredential) {
        $Global:RDSCredential
    } else {
        $Global:PKICredential
    }
    $oConnect = Connect-CLIDialogPSSession -ComputerName $sServer -Credential $oCredential `
        -Session $Global:CertificatePushSession -Message "Administrator credentials for $sServer" -AllowCancel
    if (Test-DialogAction $oConnect) { return }
    $Global:CertificatePushCredential = $oConnect.Credential
    $Global:CertificatePushSession = $oConnect.Session

    $oDeployment = Get-DeploymentPfx_CLI -ServerName $sServer -OpenSSLPath $OpenSSLPath
    if (Test-DialogAction $oDeployment) { return $oDeployment }
    if (-not $oDeployment) { return }
    try {
        $aReadAccessAccounts = Read-CLIDialogArray -Header "Accounts and groups to grant private-key Read access" `
            -TextBoxHeader "Identity" -HintMessage "Enter one target-resolvable account or group per line (for example DOMAIN\service$, DOMAIN\CertificateReaders, or IIS AppPool\MyPool)." `
            -VisibleLines 4 -AllowCancel
        if (Test-DialogAction $aReadAccessAccounts) { return $aReadAccessAccounts }
        $aReadAccessAccounts = @($aReadAccessAccounts | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ } | Select-Object -Unique)
        if ($aReadAccessAccounts.Count -eq 0) {
            Write-Host 'Enter at least one account or group.' -ForegroundColor Yellow
            return
        }

        Write-Host ""
        Write-Host "---------------------- Remote certificate push ----------------------" -ForegroundColor Blue
        Write-Host ("Computer`t`t: {0}" -f $sServer)
        Write-Host ("Certificate`t: {0}" -f $oDeployment.Certificate.Subject)
        Write-Host ("Thumbprint`t: {0}" -f $oDeployment.Certificate.Thumbprint)
        Write-Host ("Store`t`t: LocalMachine\My")
        Write-Host ("Private key`t: non-exportable")
        Write-Host ("Read access`t: {0}" -f ($aReadAccessAccounts -join ', '))
        Write-Host "---------------------------------------------------------------------" -ForegroundColor Blue
        $sConfirm = Invoke-YesNoCLIDialog -YN -Vertical -Recommended No `
            -Message "Push this certificate to $sServer and grant the listed identities Read access to its private key?" `
            -YesButtonText "&Push certificate" -NoButtonText "&Cancel"
        if ($sConfirm -ne 'Yes') { return }

        $oResult = try {
            Install-RemoteMachineCertificate -Session $Global:CertificatePushSession `
                -PfxPath $oDeployment.PfxPath -Password $oDeployment.Password `
                -ReadAccessAccount $aReadAccessAccounts -ErrorAction Stop
        } catch {
            [PSCustomObject]@{ Success = $false; Error = "$_"; ReadAccess = @() }
        }
        if (-not $oResult.Success) {
            Write-Host "Certificate push failed: $($oResult.Error)" -ForegroundColor Red
            return
        }
        Write-Host "Certificate installed in $($oResult.Store) on $sServer." -ForegroundColor Green
        Write-Host "Subject: $($oResult.Subject)"
        Write-Host "Thumbprint: $($oResult.Thumbprint)"
        Write-Host "Private-key export: disabled" -ForegroundColor Green
        foreach ($oAccess in $oResult.ReadAccess) {
            $sAccessStatus = if ($oAccess.Status -eq 'AlreadyGranted') { 'already granted' } else { 'granted' }
            Write-Host ("Read access {0}: {1} ({2})" -f $sAccessStatus, $oAccess.Account, $oAccess.SID) -ForegroundColor Green
        }
        Write-Host ""
    } finally {
        if ($oDeployment.Certificate -is [System.Security.Cryptography.X509Certificates.X509Certificate2]) {
            $oDeployment.Certificate.Dispose()
        }
    }
}
