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
        $aReadAccessAccounts = Read-CLIDialogArray -Header "Additional accounts and groups to grant private-key Read access" `
            -TextBoxHeader "Identity" -HintMessage "Enter one target-resolvable account or group per line, or leave empty to keep the default private-key permissions." `
            -VisibleLines 4 -AllowCancel
        if ($null -ne $aReadAccessAccounts -and (Test-DialogAction $aReadAccessAccounts)) { return $aReadAccessAccounts }
        $aReadAccessAccounts = @($aReadAccessAccounts | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ } | Select-Object -Unique)

        Write-Host ""
        Write-Host "---------------------- Remote certificate push ----------------------" -ForegroundColor Blue
        [pscustomobject][ordered]@{
            Computer      = $sServer
            Certificate   = $oDeployment.Certificate.Subject
            Thumbprint    = $oDeployment.Certificate.Thumbprint
            Store         = 'LocalMachine\My'
            'Private key' = 'non-exportable'
            'Read access' = $(if ($aReadAccessAccounts.Count) { $aReadAccessAccounts -join ', ' } else { '(none added; default permissions)' })
        } | Format-ListCustom -PropertiesColor Green
        Write-Host "---------------------------------------------------------------------" -ForegroundColor Blue
        $sConfirm = Invoke-YesNoCLIDialog -YN -Vertical -Recommended No `
            -Message "Push this certificate to $sServer with these private-key access settings?" `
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
