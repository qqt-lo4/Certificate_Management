function Get-APCNmcHostKeyApproval {
    [CmdletBinding()]
    Param(
        [Parameter(Mandatory)]
        [string]$ComputerName,
        [switch]$AllowLegacyAlgorithms
    )

    $oObservedKey = Get-SshHostKey -ComputerName $ComputerName -AllowLegacyAlgorithms:$AllowLegacyAlgorithms -TimeoutSec 30 -ErrorAction Stop
    $aPublicKeyParts = @($oObservedKey.PublicKey -split '\s+')
    if ($aPublicKeyParts.Count -ne 2) { throw 'The APC SSH server returned an invalid host public key.' }
    $oHostKey = ConvertFrom-SshPublicKeyBlob -Blob ([Convert]::FromBase64String($aPublicKeyParts[1]))
    $sKnownHostsPath = Join-Path $HOME (Join-Path '.ssh' 'known_hosts')
    $aEntries = @(Get-SshKnownHostEntry -Path $sKnownHostsPath -HostName $ComputerName -Port 22)
    $sBlob = [Convert]::ToBase64String($oHostKey.Blob)

    foreach ($oEntry in @($aEntries | Where-Object Revoked)) {
        if ([Convert]::ToBase64String($oEntry.Blob) -eq $sBlob) {
            throw "The APC host key $($oObservedKey.Fingerprint) is marked revoked in $sKnownHostsPath. Connection refused."
        }
    }
    foreach ($oEntry in @($aEntries | Where-Object { -not $_.Revoked })) {
        if ($oEntry.KeyType -eq $oHostKey.KeyType -and [Convert]::ToBase64String($oEntry.Blob) -eq $sBlob) {
            return [pscustomobject]@{ Fingerprint = $oHostKey.Fingerprint; KnownHostsPath = $sKnownHostsPath; NewlyTrusted = $false }
        }
    }
    if ($aEntries.Count -gt 0) {
        throw "The APC host key does not match any existing entry for $ComputerName in $sKnownHostsPath ($($oHostKey.KeyType) $($oHostKey.Fingerprint)). Verify a legitimate key rotation out of band before updating known_hosts."
    }

    $hHostKeyConfirmation = [ordered]@{
        Host = $ComputerName
        'Key type' = $oHostKey.KeyType
        Bits = $oHostKey.Bits
        Fingerprint = $oHostKey.Fingerprint
        'SSH server' = $oObservedKey.ServerVersion
    }
    $sApprove = Invoke-YesNoCLIDialog -YN -Vertical -Recommended No -InputObject $hHostKeyConfirmation `
        -InputObjectHeader 'Unrecognized APC SSH host key' `
        -Message "No host key is recorded for $ComputerName. Compare this fingerprint with the APC console or another trusted source before accepting it." `
        -YesButtonText '&Trust this host key' -NoButtonText '&Cancel'
    if ($sApprove -ne 'Yes') { return }

    Add-SshKnownHostEntry -Path $sKnownHostsPath -HostName $ComputerName -Port 22 -HostKey $oHostKey
    return [pscustomobject]@{ Fingerprint = $oHostKey.Fingerprint; KnownHostsPath = $sKnownHostsPath; NewlyTrusted = $true }
}

function New-APCNmcSshSession {
    Param(
        [Parameter(Mandatory)]
        [string]$ComputerName,
        [Parameter(Mandatory)]
        [System.Management.Automation.PSCredential]$Credential,
        [Parameter(Mandatory)]
        [object]$HostKeyApproval
    )
    New-SshSession -ComputerName $ComputerName -Credential $Credential -HostKeyPolicy Strict `
        -HostKeyFingerprint $HostKeyApproval.Fingerprint -KnownHostsPath $HostKeyApproval.KnownHostsPath `
        -AllowLegacyAlgorithms -TimeoutSec 30 -ErrorAction Stop
}

function Set-APCNmcCertificate_CLI {
    # Deploys a legacy P15 certificate to an APC NMC2. Restarting the web UI is optional.
    Param([string]$OpenSSLPath)

    $sHostRegex = '(' + (Get-DNSRegex -FullLine) + ')|(' + (Get-IPRegex -FullLine) + ')'
    $hHostParams = @{
        Header = 'APC Network Management Card to update'
        PropertyName = 'Host'
        ValidationMethod = $sHostRegex
        ErrorMessage = 'Please enter a valid host name or IP address'
        AllowCancel = $true
    }
    if ($Global:APCNmcHost) { $hHostParams.DefaultValue = $Global:APCNmcHost }
    $oHost = Read-CLIDialogValidatedValue @hHostParams
    if (Test-DialogAction $oHost) { return }
    $sHost = ([string]$oHost.Value).Trim()
    $Global:APCNmcHost = $sHost

    $oCredential = Read-CLIDialogCredential -Credential $Global:APCNmcCredential `
        -Message "SSH credentials for APC NMC $sHost" -AddCancel
    if ($null -eq $oCredential) { return }
    $Global:APCNmcCredential = $oCredential

    $sLegacyApproval = Invoke-YesNoCLIDialog -YN -Vertical -Recommended No `
        -Message 'Allow deprecated SSH algorithms for this legacy APC connection? An unknown host key will be shown for explicit approval before credentials are sent.' `
        -YesButtonText '&Allow legacy algorithms' -NoButtonText '&Cancel'
    if ($sLegacyApproval -ne 'Yes') { return }

    $oSession = $null
    $oShell = $null
    $oDeployment = $null
    $aPkiChain = @()
    $oCurrentCertificate = $null
    $sTempDir = Join-Path ([IO.Path]::GetTempPath()) ('apc-deployment-' + [guid]::NewGuid().ToString('N'))
    $sP15Path = Join-Path $sTempDir 'defaultcert.p15'
    $sBackupPath = Join-Path $sTempDir 'previous-defaultcert.p15'
    $bBackupAvailable = $false
    $bKeepBackup = $false
    $bKeepP15File = $false
    $bUploadSucceeded = $false
    $bCertificateVerified = $false
    try {
        $null = New-Item -ItemType Directory -Path $sTempDir -ErrorAction Stop
        $oHostKeyApproval = Get-APCNmcHostKeyApproval -ComputerName $sHost -AllowLegacyAlgorithms -ErrorAction Stop
        if (-not $oHostKeyApproval) { return }
        Write-Host "Connecting to APC NMC $sHost ..." -ForegroundColor Cyan
        $oSession = New-APCNmcSshSession -ComputerName $sHost -Credential $oCredential -HostKeyApproval $oHostKeyApproval
        Write-Host "SSH host key: $($oSession.HostKeyFingerprint) (matched known_hosts)" -ForegroundColor Green

        $oNmc = Get-ApcNmcInfo -Session $oSession -TimeoutSec 30 -ErrorAction Stop
        Remove-SshSession -Session $oSession
        $oSession = $null
        Write-Host "NMC model: $($oNmc.CardModel); AOS: $($oNmc.AosVersion); certificate method: $($oNmc.CertificateMethod)"
        if ($oNmc.CertificateMethod -ne 'LegacyP15') {
            Write-Host 'This NMC exposes the modern ssl command. This menu currently supports only the legacy P15 workflow; nothing was uploaded.' -ForegroundColor Yellow
            return
        }

        try {
            $oCurrentCertificate = Get-CertificateFromUrl -Url "https://$sHost" -TimeoutSeconds 5 -ErrorAction Stop
            Write-Host "Currently presented HTTPS certificate: $($oCurrentCertificate.Subject), expires $($oCurrentCertificate.NotAfter)."
        } catch {
            Write-Host "Could not read the current HTTPS certificate: $_" -ForegroundColor Yellow
        }
        $oDeployment = Get-DeploymentPfx_CLI -ServerName $sHost -CurrentCertificate $oCurrentCertificate `
            -OpenSSLPath $OpenSSLPath -ExportablePrivateKey
        if ($oCurrentCertificate) { $oCurrentCertificate.Dispose(); $oCurrentCertificate = $null }
        if (-not $oDeployment) { return }
        Write-DeploymentCertificateCheck -Certificate $oDeployment.Certificate -ServerName $sHost -CheckServerAuthentication `
            -ChainHint 'The APC web UI presents this certificate to HTTPS clients.'
        $sP7BPath = [IO.Path]::ChangeExtension($oDeployment.PfxPath, '.p7b')
        $aAdditionalCertificates = @()
        if (Test-Path -LiteralPath $sP7BPath -PathType Leaf) {
            $aPkiChain = Get-CertificateChain -CertificateFiles $sP7BPath -ErrorAction Stop
            if ($aPkiChain.Count -eq 0 -or $aPkiChain[0].Thumbprint -ne $oDeployment.Certificate.Thumbprint) {
                throw "The PKI P7B '$sP7BPath' does not contain the selected leaf certificate."
            }
            $aAdditionalCertificates = @($aPkiChain | Where-Object Thumbprint -ne $oDeployment.Certificate.Thumbprint)
            Write-Host "Using $($aAdditionalCertificates.Count) issuing/root certificate(s) from $sP7BPath." -ForegroundColor Cyan
        } else {
            Write-Host "No matching P7B found beside the selected PFX. This P15 will contain only the leaf certificate." -ForegroundColor Yellow
        }

        try {
            $oSession = New-APCNmcSshSession -ComputerName $sHost -Credential $oCredential -HostKeyApproval $oHostKeyApproval
            $null = Receive-ScpItem -Session $oSession -Path '/ssl/defaultcert.p15' `
                -Destination $sBackupPath -TimeoutSec 60 -ErrorAction Stop
            $aPreviousP15 = [IO.File]::ReadAllBytes($sBackupPath)
            $null = Get-ApcP15Content -Data $aPreviousP15 -ErrorAction Stop
            $bBackupAvailable = $true
            Write-Host "Current P15 saved temporarily for rollback: $sBackupPath" -ForegroundColor Green
        } catch {
            if (Test-Path -LiteralPath $sBackupPath) { Remove-Item -LiteralPath $sBackupPath -Force -ErrorAction SilentlyContinue }
            Write-Host "Could not read a valid backup of /ssl/defaultcert.p15: $_" -ForegroundColor Yellow
            $sNoBackupApproval = Invoke-YesNoCLIDialog -YN -Vertical -Recommended No `
                -Message 'Continue without a recoverable copy of the current APC certificate?' `
                -YesButtonText '&Continue without backup' -NoButtonText '&Cancel'
            if ($sNoBackupApproval -ne 'Yes') { return }
        } finally {
            if ($oSession) { Remove-SshSession -Session $oSession; $oSession = $null }
        }

        $sIncludeHeader = Invoke-YesNoCLIDialog -YN -Vertical -Recommended Yes `
            -Message 'Include the APC P15 header? The documented format uses it; omitting it is an unverified diagnostic option.' `
            -YesButtonText '&Include header (recommended)' -NoButtonText '&Omit header (diagnostic)'
        if ($sIncludeHeader -ne 'Yes' -and $sIncludeHeader -ne 'No') { return }
        $bWithoutHeader = $sIncludeHeader -eq 'No'
        $sUploadMode = Invoke-YesNoCLIDialog -YN -Vertical -Recommended No `
            -Message 'Test the SCP upload now, or keep the generated P15 beside the PFX for a manual web upload?' `
            -YesButtonText '&Test SCP upload' -NoButtonText '&Keep for manual upload'
        if ($sUploadMode -ne 'Yes' -and $sUploadMode -ne 'No') { return }
        $bPushP15 = $sUploadMode -eq 'Yes'
        if (-not $bPushP15) {
            $sThumbprintPrefix = if ($oDeployment.Certificate.Thumbprint -and $oDeployment.Certificate.Thumbprint.Length -ge 8) {
                $oDeployment.Certificate.Thumbprint.Substring(0, 8)
            } else { 'unknown' }
            $sManualFileName = 'APC-defaultcert-{0}-{1}.p15' -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'), $sThumbprintPrefix
            $sP15Path = Join-Path (Split-Path -Parent $oDeployment.PfxPath) $sManualFileName
        }
        $null = New-ApcP15File -Certificate $oDeployment.Certificate `
            -AdditionalCertificates $aAdditionalCertificates `
            -PrivateKeyPath $oDeployment.PrivateKeyPath -KeyPassphrase $oDeployment.PrivateKeyPassword `
            -Path $sP15Path -WithoutApcHeader:$bWithoutHeader -ErrorAction Stop
        if (-not $bPushP15) {
            $bKeepP15File = $true
            $sP15Hash = (Get-FileHash -LiteralPath $sP15Path -Algorithm SHA256 -ErrorAction Stop).Hash
            Write-Host 'Warning: the retained P15 contains private-key material. Protect it as you would the PFX and private key.' -ForegroundColor Yellow
            Write-Host "P15 retained for manual upload: $sP15Path" -ForegroundColor Green
            Write-Host "P15 SHA-256: $sP15Hash" -ForegroundColor Cyan
            return
        }
        $hConfirmation = [ordered]@{
            Host = $sHost
            NMC = $oNmc.CardModel
            AOS = $oNmc.AosVersion
            Subject = $oDeployment.Certificate.Subject
            Thumbprint = $oDeployment.Certificate.Thumbprint
            Format = if ($bWithoutHeader) { 'Raw PKCS#15 without APC header (diagnostic)' } else { 'APC P15 with header' }
            Destination = '/ssl/defaultcert.p15 (0600)'
            Backup = if ($bBackupAvailable) { 'Available for this session' } else { 'None' }
        }
        Write-Host 'Warning: APC P15 compatibility with this device has not been verified. An invalid P15 may cause the NMC to generate a self-signed certificate.' -ForegroundColor Yellow
        $sConfirm = Invoke-YesNoCLIDialog -YN -Vertical -Recommended No -InputObject $hConfirmation `
            -InputObjectHeader 'APC P15 deployment' `
            -Message "Replace the APC P15 certificate on ${sHost}? The private key will be sent over SCP." `
            -YesButtonText '&Upload certificate' -NoButtonText '&Cancel'
        if ($sConfirm -ne 'Yes') { return }

        $oSession = New-APCNmcSshSession -ComputerName $sHost -Credential $oCredential -HostKeyApproval $oHostKeyApproval
        Write-Host "Uploading P15 to ${sHost}:/ssl/defaultcert.p15 ..." -ForegroundColor Cyan
        try {
            Send-ScpItem -Session $oSession -Path $sP15Path -Destination '/ssl/defaultcert.p15' `
                -FileMode '0600' -TimeoutSec 120 -ErrorAction Stop
            $bUploadSucceeded = $true
        } catch {
            Write-Host "P15 upload failed: $_" -ForegroundColor Red
            if ($oSession) { Remove-SshSession -Session $oSession; $oSession = $null }
            if ($bBackupAvailable) {
                try {
                    $oSession = New-APCNmcSshSession -ComputerName $sHost -Credential $oCredential -HostKeyApproval $oHostKeyApproval
                    Send-ScpItem -Session $oSession -Path $sBackupPath -Destination '/ssl/defaultcert.p15' `
                        -FileMode '0600' -TimeoutSec 120 -ErrorAction Stop
                    Write-Host 'The previous P15 file was restored.' -ForegroundColor Green
                } catch {
                    $bKeepBackup = $true
                    Write-Host "Rollback upload failed. Keep the local backup at $sBackupPath and restore it manually." -ForegroundColor Red
                } finally {
                    if ($oSession) { Remove-SshSession -Session $oSession; $oSession = $null }
                }
            }
            return
        }
        Write-Host 'P15 uploaded. It may not be active in the web UI until that service is restarted.' -ForegroundColor Green

        $sRestart = Invoke-YesNoCLIDialog -YN -Vertical -Recommended No `
            -Message 'Restart the APC web UI now? reboot -Y also restarts SSH and temporarily disconnects management.' `
            -YesButtonText '&Restart web UI now' -NoButtonText '&Later'
        if ($sRestart -ne 'Yes') {
            Write-Host 'The P15 is staged; the current web UI may keep presenting the old certificate until it is restarted.' -ForegroundColor Yellow
            if ($bBackupAvailable) { $bKeepBackup = $true; Write-Host "Keep this rollback copy safe: $sBackupPath" -ForegroundColor Yellow }
            return
        }

        try {
            if ($oSession) { Remove-SshSession -Session $oSession; $oSession = $null }
            $oSession = New-APCNmcSshSession -ComputerName $sHost -Credential $oCredential -HostKeyApproval $oHostKeyApproval
            $oShell = New-SshShell -Session $oSession -Prompt '(?m)^apc>\s*$' -TimeoutSec 30 -ErrorAction Stop
            $sRestartResponse = [string](Invoke-ShellCommand -Shell $oShell -Command 'reboot -Y' -TimeoutSec 15 -Raw -ErrorAction Stop)
            if ($sRestartResponse -notmatch '(?im)^\s*E000\s*:') {
                Write-Host "The APC did not confirm the web UI restart: $sRestartResponse" -ForegroundColor Yellow
            }
        } catch {
            Write-Host "The restart command may have disconnected SSH: $_" -ForegroundColor Yellow
        } finally {
            if ($oShell) { Close-Shell -Shell $oShell; $oShell = $null }
            if ($oSession) { Remove-SshSession -Session $oSession; $oSession = $null }
        }

        Write-Host 'Waiting for the APC HTTPS certificate...' -ForegroundColor Cyan
        for ($iAttempt = 0; $iAttempt -lt 12; $iAttempt++) {
            if ($iAttempt -gt 0) { Start-Sleep -Seconds 5 }
            $oPresented = $null
            try { $oPresented = Get-CertificateFromUrl -Url "https://$sHost" -TimeoutSeconds 5 -ErrorAction Stop } catch { continue }
            try {
                if ($oPresented.Thumbprint -eq $oDeployment.Certificate.Thumbprint) {
                    $bCertificateVerified = $true
                    break
                }
            } finally { $oPresented.Dispose() }
        }
        if ($bCertificateVerified) {
            Write-Host 'The APC HTTPS endpoint now presents the deployed certificate.' -ForegroundColor Green
        } else {
            Write-Host 'The APC did not present the new certificate within 60 seconds. Check device compatibility and the P15 file.' -ForegroundColor Red
            if ($bBackupAvailable) { $bKeepBackup = $true; Write-Host "Rollback copy retained at $sBackupPath" -ForegroundColor Yellow }
        }
    } catch {
        Write-Host "APC certificate deployment failed: $_" -ForegroundColor Red
        if ($_.ScriptStackTrace) { Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray }
        if ($bUploadSucceeded -and $bBackupAvailable -and -not $bCertificateVerified) {
            $bKeepBackup = $true
            Write-Host "The P15 was uploaded but not verified. Rollback copy retained at $sBackupPath" -ForegroundColor Yellow
        }
    } finally {
        if ($oShell) { Close-Shell -Shell $oShell }
        if ($oSession) { Remove-SshSession -Session $oSession }
        if ($oDeployment -and $oDeployment.Certificate) { $oDeployment.Certificate.Dispose() }
        foreach ($oChainCertificate in $aPkiChain) { $oChainCertificate.Dispose() }
        if ($oCurrentCertificate) { $oCurrentCertificate.Dispose() }
        if (-not $bKeepP15File -and (Test-Path -LiteralPath $sP15Path)) {
            Remove-Item -LiteralPath $sP15Path -Force -ErrorAction SilentlyContinue
        }
        if (-not $bKeepBackup -and (Test-Path -LiteralPath $sTempDir)) {
            Remove-Item -LiteralPath $sTempDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}