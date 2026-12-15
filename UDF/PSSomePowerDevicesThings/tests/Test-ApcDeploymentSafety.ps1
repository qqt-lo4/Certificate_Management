$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\Project_UDF\functions\Deployment\APC\Set-APCNmcCertificate_CLI.ps1')

$script:Credential = New-Object System.Management.Automation.PSCredential(
    'apc-test', (ConvertTo-SecureString 'not-a-real-password' -AsPlainText -Force)
)
$script:PreflightMethod = 'SslCommand'
$script:Confirmations = @('Yes', 'Yes')
$script:ConfirmationIndex = 0
$script:KnownEntries = @()
$script:SessionCounter = 0
$script:SessionRemovedIds = @()
$script:PreflightSessionId = $null
$script:UploadSessionId = $null
$script:AllowUpload = $false
$script:SessionRemoved = $false
$script:PfxRequested = $false
$script:ScpCalled = $false
$script:P15Generated = $false
$script:UseChainBundle = $false
$script:ChainPfxPath = $null
$script:ChainBundlePath = $null
$script:ChainFilePassed = $null
$script:AdditionalCertificateCount = 0
$script:GeneratedP15Path = $null

function Get-DNSRegex { param([switch]$FullLine) return '.+' }
function Get-IPRegex { param([switch]$FullLine) return '.+' }
function Read-CLIDialogValidatedValue { param($Header, $PropertyName, $ValidationMethod, $ErrorMessage, [switch]$AllowCancel) [pscustomobject]@{ Value = 'apc-test.example' } }
function Test-DialogAction { param($Object) return $false }
function Read-CLIDialogCredential { param($Credential, $Message, [switch]$AddCancel) return $script:Credential }
function Invoke-YesNoCLIDialog {
    param([switch]$YN, [switch]$Vertical, $Recommended, $Message, $YesButtonText, $NoButtonText, $InputObject, $InputObjectHeader)
    $result = $script:Confirmations[$script:ConfirmationIndex]
    $script:ConfirmationIndex++
    return $result
}
function Get-SshHostKey {
    param($ComputerName, [switch]$AllowLegacyAlgorithms, $TimeoutSec, $ErrorAction)
    return [pscustomobject]@{
        PublicKey = 'ssh-rsa AQID'
        Fingerprint = 'SHA256:test-only'
        ServerVersion = 'SSH-2.0-test'
    }
}
function ConvertFrom-SshPublicKeyBlob { param([byte[]]$Blob) return [pscustomobject]@{ KeyType = 'ssh-rsa'; Blob = $Blob; Bits = 1024; Fingerprint = 'SHA256:test-only' } }
function Get-SshKnownHostEntry { param($Path, $HostName, $Port) return $script:KnownEntries }
function Add-SshKnownHostEntry {
    param($Path, $HostName, $Port, $HostKey, $ErrorAction)
    $script:KnownEntries = @([pscustomobject]@{ KeyType = $HostKey.KeyType; Blob = $HostKey.Blob; Revoked = $false })
}
function New-SshSession {
    param($ComputerName, $Credential, $HostKeyPolicy, $HostKeyFingerprint, $KnownHostsPath, [switch]$AllowLegacyAlgorithms, $TimeoutSec, $ErrorAction)
    if ($HostKeyPolicy -ne 'Strict' -or -not $AllowLegacyAlgorithms) { throw 'Unsafe SSH options in APC deployment.' }
    if ($HostKeyFingerprint -ne 'SHA256:test-only') { throw 'The probed host key was not pinned on the authenticated SSH session.' }
    $script:SessionCounter++
    return [pscustomobject]@{ ComputerName = $ComputerName; HostKeyFingerprint = 'SHA256:test-only'; Id = $script:SessionCounter }
}
function Get-ApcNmcInfo {
    param($Session, $TimeoutSec, $ErrorAction)
    $script:PreflightSessionId = $Session.Id
    return [pscustomobject]@{ CardModel = 'AP9538'; AosVersion = 'v6.5.6'; CertificateMethod = $script:PreflightMethod }
}
function Remove-SshSession { param($Session) $script:SessionRemoved = $true; $script:SessionRemovedIds += $Session.Id }
function Get-DeploymentPfx_CLI {
    param($ServerName, $CurrentCertificate, $OpenSSLPath, [switch]$ExportablePrivateKey)
    $script:PfxRequested = $true
    if (-not $ExportablePrivateKey) { throw 'APC deployment did not request an exportable PFX key.' }
    return [pscustomobject]@{
        PfxPath = if ($script:UseChainBundle) { $script:ChainPfxPath } else { Join-Path ([IO.Path]::GetTempPath()) ('apc-safety-' + [guid]::NewGuid().ToString('N') + '.pfx') }
        Certificate = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2
        PrivateKeyPath = 'C:\temp\generated-apc.key'
        PrivateKeyPassword = ConvertTo-SecureString 'test-key-password' -AsPlainText -Force
    }
}
function Get-CertificateChain {
    param([string[]]$CertificateFiles, $ErrorAction)
    $script:ChainFilePassed = $CertificateFiles[0]
    $leaf = [pscustomobject]@{ Thumbprint = $null }
    $leaf | Add-Member -MemberType ScriptMethod -Name Dispose -Value {}
    $root = [pscustomobject]@{ Thumbprint = 'test-root-thumbprint' }
    $root | Add-Member -MemberType ScriptMethod -Name Dispose -Value {}
    return @($leaf, $root)
}
function Write-DeploymentCertificateCheck { param($Certificate, $ServerName, [switch]$CheckServerAuthentication, $ChainHint) }
function Get-CertificateFromUrl { param($Url, $TimeoutSeconds, $ErrorAction) throw 'HTTPS is not available in this simulated device.' }
function Receive-ScpItem { param($Session, $Path, $Destination, $TimeoutSec, $ErrorAction) throw 'No existing P15 available in this simulated device.' }
function Send-ScpItem {
    param($Session, $Path, $Destination, $FileMode, $TimeoutSec, $ErrorAction)
    $script:ScpCalled = $true
    if (-not $script:AllowUpload) { throw 'SCP must not be called in this safety test.' }
    if ($FileMode -ne '0600' -or $Destination -ne '/ssl/defaultcert.p15') { throw 'Unsafe APC SCP parameters.' }
    $script:UploadSessionId = $Session.Id
}
function New-ApcP15File {
    param($Certificate, $AdditionalCertificates, $PrivateKeyPath, $KeyPassphrase, $Path, [switch]$WithoutApcHeader, $ErrorAction)
    $script:P15Generated = $true
    $script:KeyPathPassed = $PrivateKeyPath
    $script:KeyPassphrasePassed = $KeyPassphrase
    $script:WithoutApcHeaderPassed = $WithoutApcHeader.IsPresent
    $script:AdditionalCertificateCount = @($AdditionalCertificates).Count
    $script:GeneratedP15Path = $Path
    [IO.File]::WriteAllBytes($Path, [byte[]]@(1, 2, 3))
}

Set-APCNmcCertificate_CLI
if ($script:PfxRequested -or $script:ScpCalled -or $script:P15Generated -or -not $script:SessionRemoved) {
    throw 'The modern ssl method did not stop safely before PFX selection or upload.'
}
if ($script:KnownEntries.Count -ne 1 -or $script:ConfirmationIndex -ne 2) {
    throw 'The unknown host key was not explicitly approved and recorded before the authenticated session.'
}

$script:PreflightMethod = 'LegacyP15'
$script:Confirmations = @('Yes', 'No')
$script:ConfirmationIndex = 0
$script:SessionRemoved = $false
$script:PfxRequested = $false
$script:ScpCalled = $false
$script:P15Generated = $false
Set-APCNmcCertificate_CLI
if (-not $script:PfxRequested -or -not $script:SessionRemoved -or $script:ScpCalled -or $script:P15Generated) {
    throw 'Declining to continue without a backup did not stop before P15 generation and upload.'
}

$script:Confirmations = @('Yes', 'Yes', 'Yes', 'Yes', 'No')
$script:ConfirmationIndex = 0
$script:SessionRemoved = $false
$script:ScpCalled = $false
$script:P15Generated = $false
$script:KeyPathPassed = $null
$script:KeyPassphrasePassed = $null
Set-APCNmcCertificate_CLI
if (-not $script:P15Generated -or $script:KeyPathPassed -ne 'C:\temp\generated-apc.key' -or
    $null -eq $script:KeyPassphrasePassed -or $script:WithoutApcHeaderPassed -or $script:ScpCalled -or -not $script:SessionRemoved) {
    throw 'The original private-key PEM was not passed to P15 generation before the upload confirmation.'
}

$script:Confirmations = @('Yes', 'Yes', 'No', 'Yes', 'No')
$script:ConfirmationIndex = 0
$script:SessionRemoved = $false
$script:ScpCalled = $false
$script:P15Generated = $false
$script:WithoutApcHeaderPassed = $false
Set-APCNmcCertificate_CLI
if (-not $script:P15Generated -or -not $script:WithoutApcHeaderPassed -or $script:ScpCalled) {
    throw 'The explicit no-header diagnostic choice was not passed to generation or was uploaded without final approval.'
}

$script:Confirmations = @('Yes', 'Yes', 'No', 'No')
$script:KnownEntries = @([pscustomobject]@{ KeyType = 'ssh-rsa'; Blob = [byte[]]@(9, 8, 7); Revoked = $false })
$script:Confirmations = @('Yes')
$script:ConfirmationIndex = 0
$script:SessionRemoved = $false
$script:PfxRequested = $false
$script:ScpCalled = $false
Set-APCNmcCertificate_CLI
if ($script:PfxRequested -or $script:ScpCalled -or $script:SessionRemoved -or $script:ConfirmationIndex -ne 1) {
    throw 'A changed known host key was not refused before authentication.'
}

$script:KnownEntries = @()
$script:Confirmations = @('Yes', 'Yes', 'Yes', 'Yes', 'Yes', 'Yes', 'No')
$script:ConfirmationIndex = 0
$script:SessionCounter = 0
$script:SessionRemovedIds = @()
$script:PreflightSessionId = $null
$script:UploadSessionId = $null
$script:SessionRemoved = $false
$script:PfxRequested = $false
$script:ScpCalled = $false
$script:P15Generated = $false
$script:AllowUpload = $true
Set-APCNmcCertificate_CLI
if (-not $script:ScpCalled -or -not $script:P15Generated -or
    $script:UploadSessionId -eq $script:PreflightSessionId -or
    $script:SessionRemovedIds -notcontains $script:PreflightSessionId -or
    $script:SessionRemovedIds -notcontains $script:UploadSessionId) {
    throw 'The APC P15 upload did not use a fresh SSH session after the backup SCP attempt.'
}

$script:UseChainBundle = $true
$script:ChainPfxPath = Join-Path ([IO.Path]::GetTempPath()) ('apc-safety-chain-' + [guid]::NewGuid().ToString('N') + '.pfx')
$script:ChainBundlePath = [IO.Path]::ChangeExtension($script:ChainPfxPath, '.p7b')
[IO.File]::WriteAllBytes($script:ChainBundlePath, [byte[]]@(1))
try {
    $script:Confirmations = @('Yes', 'Yes', 'Yes', 'No')
    $script:ConfirmationIndex = 0
    $script:P15Generated = $false
    $script:ScpCalled = $false
    $script:AdditionalCertificateCount = 0
    Set-APCNmcCertificate_CLI
    if (-not $script:P15Generated -or $script:ChainFilePassed -ne $script:ChainBundlePath -or
        $script:AdditionalCertificateCount -ne 1 -or $script:ScpCalled) {
        throw "P7B handoff failed: generated=$script:P15Generated; file='$script:ChainFilePassed'; expected='$script:ChainBundlePath'; extraCerts=$script:AdditionalCertificateCount; uploaded=$script:ScpCalled."
    }
    if (-not (Test-Path -LiteralPath $script:GeneratedP15Path -PathType Leaf) -or
        (Split-Path -Parent $script:GeneratedP15Path) -ne (Split-Path -Parent $script:ChainPfxPath)) {
        throw 'Manual-upload mode did not retain the P15 beside the selected PFX.'
    }
} finally {
    if ($script:GeneratedP15Path -and (Test-Path -LiteralPath $script:GeneratedP15Path)) {
        Remove-Item -LiteralPath $script:GeneratedP15Path -Force
    }
    if (Test-Path -LiteralPath $script:ChainBundlePath) { Remove-Item -LiteralPath $script:ChainBundlePath -Force }
}

Write-Output 'APC deployment safety tests passed.'