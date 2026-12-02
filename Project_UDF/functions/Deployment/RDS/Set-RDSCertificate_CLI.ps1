function Set-RDSCertificate_CLI {
    # Change the certificate used by a Remote Desktop Services server:
    #   - Connection Broker deployment: Set-RDCertificate on the chosen roles
    #   - Standalone Session Host: import into LocalMachine\My and bind to the RDP-tcp listener
    # The actual work is done by the PSSomeRDSThings module (Get-/Set-RDSCertificate).

    # 1. Target server
    $sServerRegex = "(" + (Get-DNSRegex -FullLine) + ")|(" + (Get-IPRegex -FullLine) + ")"
    $hServerParams = @{
        Header           = "RDS server to update (in a Connection Broker deployment, enter the broker)"
        PropertyName     = "Server"
        ValidationMethod = $sServerRegex
        ErrorMessage     = "Please enter a valid server name or IP address"
        AllowCancel      = $true
    }
    if ($Global:RDSServer) { $hServerParams.DefaultValue = $Global:RDSServer }
    $oServer = Read-CLIDialogValidatedValue @hServerParams
    if ($null -eq $oServer -or ($oServer.PSTypeNames -and $oServer.PSTypeNames[0] -like "DialogResult.Action.*")) { return }
    $sServer = ([string]$oServer.Value).Trim()
    $Global:RDSServer = $sServer

    # 2. Connect (reuse the PKI credential as a starting point, admins often use the same account)
    if ($Global:RDSSession -and ($Global:RDSSession.ComputerName -ne $sServer)) {
        Remove-PSSession -Session $Global:RDSSession -ErrorAction SilentlyContinue
        $Global:RDSSession = $null
    }
    $oCredential = if ($Global:RDSCredential) { $Global:RDSCredential } else { $Global:PKICredential }
    $oConnect = Connect-CLIDialogPSSession -ComputerName $sServer -Credential $oCredential -Session $Global:RDSSession `
        -Message "Please provide administrator credentials to connect to" -AllowCancel
    if ($null -eq $oConnect -or ($oConnect.PSTypeNames -and $oConnect.PSTypeNames[0] -like "DialogResult.Action.*")) { return }
    $Global:RDSCredential = $oConnect.Credential
    $Global:RDSSession = $oConnect.Session

    # 3. Detect deployment mode and show the certificates currently in use
    Write-Host "Reading RDS configuration on $sServer ..." -ForegroundColor Cyan
    try {
        $sMode = Get-RDSDeploymentMode -Session $Global:RDSSession -ErrorAction Stop
        $oBefore = Get-RDSCertificate -Session $Global:RDSSession -DeploymentMode $sMode -Credential $Global:RDSCredential -ErrorAction Stop
    } catch {
        Write-Host "Unable to read the RDS configuration: $_" -ForegroundColor Red
        if ($_.InvocationInfo.PositionMessage) { Write-Host $_.InvocationInfo.PositionMessage -ForegroundColor DarkGray }
        if ($_.ScriptStackTrace) { Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray }
        Write-Host ""
        return
    }
    Write-RDSCertificateInfo -RDSCertInfo $oBefore
    if ($sMode -eq "Standalone") {
        Write-Host "No Connection Broker detected: the certificate will be bound to the RDP-tcp listener." -ForegroundColor Yellow
        Write-Host "If this server belongs to a broker deployment, run this menu against the broker instead." -ForegroundColor Yellow
        Write-Host ""
    }

    # 4. Certificate to deploy: renewal, new request or existing PFX (shared with the other servers)
    $oCurrentX509 = $null
    $oCurrentInfo = $oBefore.Certificates | Where-Object { $_.RawData } | Select-Object -First 1
    if ($oCurrentInfo) {
        try {
            $oCurrentX509 = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2(,[byte[]]@($oCurrentInfo.RawData))
        } catch {
            Write-Verbose "Could not parse the current certificate: $_"
        }
    }
    $oPfx = Get-DeploymentPfx_CLI -ServerName $sServer -CurrentCertificate $oCurrentX509 -OpenSSLPath $OpenSSLPath
    if (-not $oPfx) { return }
    $sPfxPath = $oPfx.PfxPath
    $ssPfxPwd = $oPfx.Password
    $oNewCert = $oPfx.Certificate

    # 5. Show the new certificate and warn when it does not look right for this server.
    # RDP clients check the whole chain, revocation included, to accept signed RDP files (RD
    # Publishing): an expired or unreachable CRL makes RemoteApps fail to start.
    Write-DeploymentCertificateCheck -Certificate $oNewCert -ServerName $sServer `
        -ChainHint "RDP clients may refuse signed RemoteApp files (check that the CRLs of the chain are published and not expired)."

    # 6. Broker mode: choose the roles
    $hSetParams = @{
        Session        = $Global:RDSSession
        PfxPath        = $sPfxPath
        Password       = $ssPfxPwd
        DeploymentMode = $sMode
        Credential     = $Global:RDSCredential
    }
    $sTarget = "the RDP-tcp listener"
    if ($sMode -eq "Broker") {
        $aRoles = Read-RDSRoles -CurrentCertificates $oBefore.Certificates
        if ($null -eq $aRoles -or ($aRoles.PSTypeNames -and $aRoles.PSTypeNames[0] -like "DialogResult.Action.*")) { return }
        $hSetParams.Roles = $aRoles
        $sTarget = "these roles: " + ($aRoles -join ", ")
    }

    # 7. Confirm and deploy
    $sConfirm = Invoke-YesNoCLIDialog -YN -Vertical -Message "Deploy this certificate on $sServer for $sTarget ?" `
        -YesButtonText "&Yes, deploy it" -NoButtonText "&No, cancel"
    if ($sConfirm -ne "Yes") { return }

    Write-Host "Deploying certificate on $sServer ..." -ForegroundColor Cyan
    $oResult = try {
        Set-RDSCertificate @hSetParams -ErrorAction Stop
    } catch {
        Write-Host "Deployment failed: $_" -ForegroundColor Red
        if ($_.ScriptStackTrace) { Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray }
        Write-Host ""
        return
    }
    foreach ($oRole in $oResult.RoleResults) {
        if ($oRole.Success) {
            Write-Host ("  [OK]     {0}" -f $oRole.Role) -ForegroundColor Green
            if ($oRole.Warning) { Write-Host ("           {0}" -f $oRole.Warning) -ForegroundColor Yellow }
        } else {
            Write-Host ("  [FAILED] {0} : {1}" -f $oRole.Role, $oRole.Error) -ForegroundColor Red
        }
    }
    if ($oResult.Success) {
        Write-Host "Certificate deployed successfully." -ForegroundColor Green
    } else {
        Write-Host "Some roles could not be updated." -ForegroundColor Red
    }

    # 8. Show the resulting configuration
    try {
        $oAfter = Get-RDSCertificate -Session $Global:RDSSession -DeploymentMode $sMode -Credential $Global:RDSCredential -ErrorAction Stop
        Write-RDSCertificateInfo -RDSCertInfo $oAfter -Title "RDS certificates after update"
    } catch {
        Write-Host "Unable to read back the RDS configuration: $_" -ForegroundColor Yellow
        Write-Host ""
    }
}
