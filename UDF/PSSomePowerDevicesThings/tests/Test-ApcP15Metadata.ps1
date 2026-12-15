[CmdletBinding(DefaultParameterSetName = 'Remote')]
Param(
    [Parameter(Mandatory, ParameterSetName = 'Remote')]
    [string]$ComputerName,
    [Parameter(Mandatory, ParameterSetName = 'Remote')]
    [System.Management.Automation.PSCredential]$Credential,
    [Parameter(Mandatory, ParameterSetName = 'Remote')]
    [ValidateNotNullOrEmpty()]
    [string]$HostKeyFingerprint,
    [Parameter(ParameterSetName = 'Remote')]
    [ValidateRange(1, 65535)]
    [int]$Port = 22,
    [Parameter(ParameterSetName = 'Remote')]
    [switch]$AllowLegacyAlgorithms,
    [Parameter(ParameterSetName = 'Remote')]
    [ValidateNotNullOrEmpty()]
    [string]$RemotePath = '/ssl/defaultcert.p15',
    [Parameter(Mandatory, ParameterSetName = 'Local')]
    [string]$Path
)

$ErrorActionPreference = 'Stop'
$sProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).ProviderPath
Import-Module (Join-Path $sProjectRoot 'UDF\PSSomeCertificatesThings') -Force -WarningAction SilentlyContinue
Import-Module (Join-Path $sProjectRoot 'UDF\PSSomePowerDevicesThings') -Force -WarningAction SilentlyContinue

$oSession = $null
$sTempDir = $null
$aData = $null
$aPayload = $null
$aCertificates = @()
try {
    if ($PSCmdlet.ParameterSetName -eq 'Remote') {
        if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
            throw 'Remote analysis requires Windows to restrict access to the temporary copy.'
        }
        Import-Module (Join-Path $sProjectRoot 'UDF\PSSomeSshThings') -Force -WarningAction SilentlyContinue
        $sTempDir = Join-Path ([IO.Path]::GetTempPath()) ('apc-p15-metadata-' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $sTempDir -ErrorAction Stop
        $oIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()
        try { $oUserSid = $oIdentity.User } finally { $oIdentity.Dispose() }
        $oAcl = New-Object System.Security.AccessControl.DirectorySecurity
        $oAcl.SetAccessRuleProtection($true, $false)
        $oRule = New-Object System.Security.AccessControl.FileSystemAccessRule(
            $oUserSid, [Security.AccessControl.FileSystemRights]::FullControl,
            ([Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [Security.AccessControl.InheritanceFlags]::ObjectInherit),
            [Security.AccessControl.PropagationFlags]::None, [Security.AccessControl.AccessControlType]::Allow)
        $oAcl.AddAccessRule($oRule)
        Set-Acl -LiteralPath $sTempDir -AclObject $oAcl -ErrorAction Stop

        $sLocalPath = Join-Path $sTempDir 'defaultcert.p15'
        $oSession = New-SshSession -ComputerName $ComputerName -Port $Port -Credential $Credential `
            -HostKeyFingerprint $HostKeyFingerprint -AllowLegacyAlgorithms:$AllowLegacyAlgorithms `
            -TimeoutSec 30 -ErrorAction Stop
        $aReceived = @(Receive-ScpItem -Session $oSession -Path $RemotePath `
            -Destination $sLocalPath -TimeoutSec 60 -ErrorAction Stop)
        if ($aReceived.Count -ne 1 -or -not (Test-Path -LiteralPath $sLocalPath -PathType Leaf)) {
            throw 'SCP did not return the requested P15 file; no conclusion can be drawn about its contents.'
        }
    } else {
        $sLocalPath = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).ProviderPath
    }

    $aData = [IO.File]::ReadAllBytes($sLocalPath)
    if ($aData.Length -eq 0) { throw 'The P15 file is empty.' }
    $sFormat = 'PKCS#15'
    if ($aData.Length -ge 8 -and [BitConverter]::ToUInt32($aData, 0) -eq 1 -and
        [BitConverter]::ToUInt32($aData, 4) -eq 1) {
        $sFormat = 'APC P15'
        $aPayload = Get-ApcP15Content -Data $aData -ErrorAction Stop
    } else {
        $aPayload = $aData
    }
    Write-Host "P15 format: $sFormat; size: $($aData.Length) bytes."
    $aCertificates = @(Get-CertificateFromPkcs15 -Data $aPayload -ErrorAction Stop)
    foreach ($oCertificate in $aCertificates) {
        $oSha256 = [Security.Cryptography.SHA256]::Create()
        try { $sSha256 = [BitConverter]::ToString($oSha256.ComputeHash($oCertificate.RawData)).Replace('-', '') }
        finally { $oSha256.Dispose() }
        [pscustomobject]@{
            Subject = $oCertificate.Subject
            Issuer = $oCertificate.Issuer
            NotBefore = $oCertificate.NotBefore
            NotAfter = $oCertificate.NotAfter
            ThumbprintSHA1 = $oCertificate.Thumbprint
            ThumbprintSHA256 = $sSha256
        }
    }
} finally {
    foreach ($oCertificate in $aCertificates) { $oCertificate.Dispose() }
    if ($aPayload -is [byte[]] -and -not [object]::ReferenceEquals($aPayload, $aData)) { [Array]::Clear($aPayload, 0, $aPayload.Length) }
    if ($aData -is [byte[]]) { [Array]::Clear($aData, 0, $aData.Length) }
    if ($oSession) { Remove-SshSession -Session $oSession -ErrorAction SilentlyContinue }
    if ($sTempDir -and (Test-Path -LiteralPath $sTempDir)) {
        try { Remove-Item -LiteralPath $sTempDir -Recurse -Force -ErrorAction Stop }
        catch { Write-Warning "Could not remove the sensitive temporary copy in $sTempDir. Remove it manually." }
    }
}