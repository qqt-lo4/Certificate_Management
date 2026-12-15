$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\UDF\PSSomeCertificatesThings') -Force -WarningAction SilentlyContinue

foreach ($iSize in @(0, 1, 127, 128, 255, 256, 65535, 65536)) {
    [byte[]]$aContent = New-Object byte[] $iSize
    if ($iSize -gt 0) { $aContent[$iSize - 1] = 123 }
    [byte[]]$aEncoded = New-DerElement -Tag 0x04 -Content $aContent
    $oElement = Read-DerElement -Data $aEncoded -Offset 0
    if ($oElement.Tag -ne 0x04 -or $oElement.Length -ne $iSize -or $oElement.End -ne $aEncoded.Length -or
        ($iSize -gt 0 -and $aEncoded[$aEncoded.Length - 1] -ne 123)) {
        throw "DER round-trip failed for length $iSize."
    }
    $sPrefix = switch ($iSize) {
        0 { '0400' } 127 { '047F' } 128 { '048180' } 255 { '0481FF' }
        256 { '04820100' } 65536 { '0483010000' } default { '' }
    }
    if ($sPrefix -and -not ([BitConverter]::ToString($aEncoded).Replace('-', '').StartsWith($sPrefix))) {
        throw "Incorrect DER length encoding for $iSize."
    }
}

try {
    New-DerElement -Tag 0x1f -Content ([byte[]]@()) | Out-Null
    throw 'Multi-octet tag was accepted.'
} catch {
    if ($_.Exception.Message -notlike 'Multi-octet ASN.1 tags are not supported*') { throw }
}

$aEncoded = New-Pkcs15ContentInfo -Content ([byte[]]@(0x30, 0x00))
if ([BitConverter]::ToString($aEncoded).Replace('-', '') -ne '3010060A2A864886F70D010F0301A0023000') {
    throw 'Incorrect PKCS#15 ContentInfo encoding.'
}
$oOuter = Read-DerElement -Data $aEncoded -Offset 0
$aChildren = @(Get-DerChildren -Data $aEncoded -Parent $oOuter)
if ($oOuter.Tag -ne 0x30 -or $aChildren.Count -ne 2 -or $aChildren[1].Tag -ne 0xa0 -or
    (ConvertFrom-DerObjectIdentifier -Data $aEncoded -Element $aChildren[0]) -ne '1.2.840.113549.1.15.3.1') {
    throw 'Incorrect PKCS#15 ContentInfo structure.'
}

$aContent = New-DerElement -Tag 0x30 -Content ([byte[]](New-Object byte[] 256))
$aEncoded = New-Pkcs15ContentInfo -Content $aContent
$oOuter = Read-DerElement -Data $aEncoded -Offset 0
$aChildren = @(Get-DerChildren -Data $aEncoded -Parent $oOuter)
if ($aChildren.Count -ne 2 -or $aChildren[1].Length -ne $aContent.Length -or
    [Convert]::ToBase64String($aEncoded[$aChildren[1].ContentStart..($aChildren[1].End - 1)]) -ne [Convert]::ToBase64String($aContent)) {
    throw 'PKCS#15 ContentInfo did not preserve long content.'
}

foreach ($aInvalid in @([byte[]]@(0x04, 0x00), [byte[]]@(0x30, 0x00, 0x00), [byte[]]@(0x30, 0x01))) {
    $bRejected = $false
    try { New-Pkcs15ContentInfo -Content $aInvalid | Out-Null } catch { $bRejected = $true }
    if (-not $bRejected) { throw 'Invalid PKCS#15 content was accepted.' }
}

$sPem = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\tools\OpenSSL-Win64\PEM\cert.pem'))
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
    $aFound = @(Get-CertificateFromPkcs15 -Data $aPkcs15)
    try {
        if ($aFound.Count -ne 1 -or $aFound[0].Thumbprint -ne $oExpected.Thumbprint -or $aFound[0].HasPrivateKey) {
            throw 'PKCS#15 certificate extraction failed.'
        }
    } finally { foreach ($oFound in $aFound) { $oFound.Dispose() } }
    . (Join-Path $PSScriptRoot '..\Project_UDF\functions\Viewer\Read-CertificateFile.ps1')
    . (Join-Path $PSScriptRoot '..\Project_UDF\functions\Storage\Get-CertificateFileInFolder.ps1')
    $sTempDir = Join-Path ([IO.Path]::GetTempPath()) ('pkcs15-test-' + [guid]::NewGuid().ToString('N'))
    try {
        $null = New-Item -ItemType Directory -Path $sTempDir -ErrorAction Stop
        $sPath = Join-Path $sTempDir 'certificate.P15'
        [IO.File]::WriteAllBytes($sPath, $aPkcs15)
        if (@(Get-CertificateFileInFolder -Path $sTempDir).Count -ne 1) { throw 'P15 was not listed by the viewer.' }
        $aFound = @(Read-CertificateFile -Path $sPath)
        try {
            if ($aFound.Count -ne 1 -or $aFound[0].Thumbprint -ne $oExpected.Thumbprint) { throw 'Viewer failed to load the P15 certificate.' }
        } finally { foreach ($oFound in $aFound) { $oFound.Dispose() } }
    } finally {
        if (Test-Path -LiteralPath $sTempDir) { Remove-Item -LiteralPath $sTempDir -Recurse -Force }
    }
    $aWrongOid = [byte[]]$aPkcs15.Clone()
    $aWrongOid[13] = 2
    $bRejected = $false
    try { Get-CertificateFromPkcs15 -Data $aWrongOid | Out-Null } catch { $bRejected = $_.Exception.Message -like '*content type*' }
    if (-not $bRejected) { throw 'Unexpected content type was accepted.' }
    $aEmptyGroups = New-DerElement -Tag 0x30 -Content ([byte[]]@())
    $aKeyOnlyContent = New-DerElement -Tag 0x30 -Content ([byte[]]@([byte]0x02, 0x01, 0x00) + $aEmptyGroups)
    $bRejected = $false
    try { Get-CertificateFromPkcs15 -Data (New-Pkcs15ContentInfo -Content $aKeyOnlyContent) | Out-Null } catch { $bRejected = $_.Exception.Message -like '*No directly embedded X.509 certificate*' }
    if (-not $bRejected) { throw 'PKCS#15 content without certificates was not reported.' }
} finally { $oExpected.Dispose() }

Write-Output 'DER and PKCS#15 tests passed.'