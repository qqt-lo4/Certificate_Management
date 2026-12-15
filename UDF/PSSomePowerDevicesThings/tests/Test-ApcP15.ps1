$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\..\PSSomeCertificatesThings') -Force -WarningAction SilentlyContinue
Import-Module (Join-Path $PSScriptRoot '..') -Force -WarningAction SilentlyContinue
Import-Module (Join-Path $PSScriptRoot '..\..\..\Project_UDF') -Force -WarningAction SilentlyContinue

$sPem = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\..\..\tools\OpenSSL-Win64\PEM\cert.pem'))
$oMatch = [regex]::Match($sPem, '-----BEGIN CERTIFICATE-----(?<data>[A-Za-z0-9+/=\s]+)-----END CERTIFICATE-----')
if (-not $oMatch.Success) { throw 'Test certificate not found.' }
$aCertificate = [Convert]::FromBase64String($oMatch.Groups['data'].Value)
$oExpected = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2(,$aCertificate)
try {
    $aDirect = New-DerElement -Tag 0xa0 -Content $aCertificate
    $aValue = New-DerElement -Tag 0xa1 -Content (New-DerElement -Tag 0x30 -Content $aDirect)
    $aCertObject = New-DerElement -Tag 0x30 -Content ([byte[]]@([byte]0x30, 0, 0x30, 0) + $aValue)
    $aCertDirectory = New-DerElement -Tag 0xa4 -Content (New-DerElement -Tag 0xa0 -Content $aCertObject)
    $aGroups = New-DerElement -Tag 0x30 -Content $aCertDirectory
    $aContent = New-DerElement -Tag 0x30 -Content ([byte[]]@([byte]0x02, 0x01, 0x00) + $aGroups)
    $aPkcs15 = New-Pkcs15ContentInfo -Content $aContent
    $aHeader = New-Object byte[] 228
    $aHeader[0] = 1; $aHeader[4] = 1
    [Array]::Copy([BitConverter]::GetBytes([uint32]$aPkcs15.Length), 0, $aHeader, 216, 4)
    $aApcP15 = [byte[]]($aHeader + $aPkcs15)
    $aFound = @(Get-CertificateFromPkcs15 -Data (Get-ApcP15Content -Data $aApcP15))
    try {
        if ($aFound.Count -ne 1 -or $aFound[0].Thumbprint -ne $oExpected.Thumbprint -or $aFound[0].HasPrivateKey) {
            throw 'APC P15 certificate extraction failed.'
        }
    } finally { foreach ($oFound in $aFound) { $oFound.Dispose() } }

    $sTempDir = Join-Path ([IO.Path]::GetTempPath()) ('apc-p15-test-' + [guid]::NewGuid().ToString('N'))
    try {
        $null = New-Item -ItemType Directory -Path $sTempDir -ErrorAction Stop
        $sPath = Join-Path $sTempDir 'certificate.P15'
        [IO.File]::WriteAllBytes($sPath, $aApcP15)
        if (@(Get-CertificateFileInFolder -Path $sTempDir).Count -ne 1) { throw 'APC P15 was not listed by the viewer.' }
        $aFound = @(Read-CertificateFile -Path $sPath)
        try {
            if ($aFound.Count -ne 1 -or $aFound[0].Thumbprint -ne $oExpected.Thumbprint) { throw 'Viewer failed to load the APC P15 certificate.' }
        } finally { foreach ($oFound in $aFound) { $oFound.Dispose() } }
    } finally {
        if (Test-Path -LiteralPath $sTempDir) { Remove-Item -LiteralPath $sTempDir -Recurse -Force }
    }

    [Array]::Copy([BitConverter]::GetBytes([uint32]($aPkcs15.Length + 1)), 0, $aHeader, 216, 4)
    $bRejected = $false
    try { Get-ApcP15Content -Data ([byte[]]($aHeader + $aPkcs15)) | Out-Null } catch { $bRejected = $_.Exception.Message -like '*content length*' }
    if (-not $bRejected) { throw 'Invalid APC length was accepted.' }
    $bRejected = $false
    try { Get-ApcP15Content -Data ([byte[]]@(1, 0, 0, 0, 1, 0, 0, 0)) | Out-Null } catch { $bRejected = $_.Exception.Message -like '*truncated*' }
    if (-not $bRejected) { throw 'Truncated APC header was accepted.' }
    $aHeader[0] = 0
    $bRejected = $false
    try { Get-ApcP15Content -Data $aHeader | Out-Null } catch { $bRejected = $_.Exception.Message -like '*Invalid*' }
    if (-not $bRejected) { throw 'Invalid APC header signature was accepted.' }
} finally { $oExpected.Dispose() }

Write-Output 'APC P15 tests passed.'