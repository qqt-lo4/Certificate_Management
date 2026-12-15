$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..') -Force -WarningAction SilentlyContinue

function Get-TestPbkdf2 {
    Param([byte[]]$Password, [byte[]]$Salt, [int]$Iterations, [int]$Length, [string]$Hash)
    $oHmac = if ($Hash -eq 'SHA256') { New-Object System.Security.Cryptography.HMACSHA256 } else { New-Object System.Security.Cryptography.HMACSHA1 }
    try {
        $oHmac.Key = $Password
        $iHashSize = $oHmac.HashSize / 8
        $aOutput = New-Object byte[] $Length
        $iOffset = 0
        for ($iBlock = 1; $iOffset -lt $Length; $iBlock++) {
            $aCounter = [BitConverter]::GetBytes([uint32]$iBlock)
            [Array]::Reverse($aCounter)
            $aU = $oHmac.ComputeHash([byte[]]($Salt + $aCounter))
            $aBlock = [byte[]]$aU.Clone()
            for ($iRound = 1; $iRound -lt $Iterations; $iRound++) {
                $aU = $oHmac.ComputeHash($aU)
                for ($iByte = 0; $iByte -lt $iHashSize; $iByte++) { $aBlock[$iByte] = $aBlock[$iByte] -bxor $aU[$iByte] }
            }
            $iCopy = [Math]::Min($iHashSize, $Length - $iOffset)
            [Array]::Copy($aBlock, 0, $aOutput, $iOffset, $iCopy)
            $iOffset += $iCopy
        }
        return ,$aOutput
    } finally { $oHmac.Dispose() }
}

function Invoke-Test3Des {
    Param([byte[]]$Key, [byte[]]$Iv, [byte[]]$Data, [switch]$Decrypt)
    $oCipher = [System.Security.Cryptography.TripleDES]::Create()
    try {
        $oCipher.Mode = [System.Security.Cryptography.CipherMode]::CBC
        $oCipher.Padding = [System.Security.Cryptography.PaddingMode]::None
        $oTransform = if ($Decrypt) { $oCipher.CreateDecryptor($Key, $Iv) } else { $oCipher.CreateEncryptor($Key, $Iv) }
        try { return ,$oTransform.TransformFinalBlock($Data, 0, $Data.Length) }
        finally { $oTransform.Dispose() }
    } finally { $oCipher.Dispose() }
}

$aVectorKey = [byte[]]('6A 89 70 BF 68 C9 2C AE A8 4A 8D F2 85 10 85 86 07 12 63 80 CC 47 AB 2D'.Split(' ') | ForEach-Object { [Convert]::ToByte($_, 16) })
$aVectorIv = [byte[]]('BA F1 CA 79 31 21 3C 4E'.Split(' ') | ForEach-Object { [Convert]::ToByte($_, 16) })
$aVectorPlain = [byte[]]('20 73 9C 82 8C 63 7D 88 72 23 A2 F9 65 B5 66 EB 01 4B 0F A5 D5 23 00 A3 F7 EA 40 FF FC 57 72 03 C7 1B AF 3B FA 06 0A 45'.Split(' ') | ForEach-Object { [Convert]::ToByte($_, 16) })
$aVectorFirst = Invoke-Test3Des -Key $aVectorKey -Iv $aVectorIv -Data $aVectorPlain
$aVectorNextIv = [byte[]]$aVectorFirst[($aVectorFirst.Length - 8)..($aVectorFirst.Length - 1)]
$aVectorWrapped = Invoke-Test3Des -Key $aVectorKey -Iv $aVectorNextIv -Data $aVectorFirst
if ([BitConverter]::ToString($aVectorWrapped) -ne 'C0-3C-51-4A-BD-B9-E2-C5-AA-C0-38-57-2B-5E-24-55-38-76-B3-77-AA-FB-82-EC-A5-A9-D7-3F-8A-B1-43-D9-EC-74-E6-CA-D7-DB-26-0C') {
    throw 'RFC 3211 3DES key-wrap test vector failed.'
}

function Get-TestCrc16Xmodem {
    Param([byte[]]$Data)
    [uint16]$iCrc = 0
    foreach ($iByte in $Data) {
        $iCrc = $iCrc -bxor ([uint16]$iByte -shl 8)
        for ($iBit = 0; $iBit -lt 8; $iBit++) {
            if (($iCrc -band 0x8000) -ne 0) { $iCrc = [uint16](($iCrc -shl 1) -bxor 0x1021) }
            else { $iCrc = [uint16]($iCrc -shl 1) }
        }
    }
    return $iCrc
}

function Get-TestDerIntegerBytes {
    Param([byte[]]$Data, $ExplicitElement)
    if ($ExplicitElement.Tag -lt 0x83 -or $ExplicitElement.Tag -gt 0x87 -or $ExplicitElement.Length -eq 0) { throw 'Expected an implicitly tagged RSA integer.' }
    $aValue = [byte[]]$Data[$ExplicitElement.ContentStart..($ExplicitElement.End - 1)]
    if ($aValue.Length -gt 1 -and $aValue[0] -eq 0) { $aValue = [byte[]]$aValue[1..($aValue.Length - 1)] }
    return ,$aValue
}

function New-TestDerInteger {
    Param([byte[]]$Value)
    $iStart = 0
    while ($iStart -lt ($Value.Length - 1) -and $Value[$iStart] -eq 0) { $iStart++ }
    $aValue = [byte[]]$Value[$iStart..($Value.Length - 1)]
    if (($aValue[0] -band 0x80) -ne 0) { $aValue = [byte[]]@([byte]0) + $aValue }
    return ,(New-DerElement -Tag 0x02 -Content $aValue)
}

$rsa = [System.Security.Cryptography.RSA]::Create(2048)
$rootRsa = [System.Security.Cryptography.RSA]::Create(2048)
$rootRequest = [System.Security.Cryptography.X509Certificates.CertificateRequest]::new(
    'CN=APC P15 Test Root', $rootRsa,
    [System.Security.Cryptography.HashAlgorithmName]::SHA256,
    [System.Security.Cryptography.RSASignaturePadding]::Pkcs1
)
$rootRequest.CertificateExtensions.Add([System.Security.Cryptography.X509Certificates.X509BasicConstraintsExtension]::new($true, $true, 1, $true))
$rootRequest.CertificateExtensions.Add([System.Security.Cryptography.X509Certificates.X509KeyUsageExtension]::new(
    [System.Security.Cryptography.X509Certificates.X509KeyUsageFlags]::KeyCertSign -bor [System.Security.Cryptography.X509Certificates.X509KeyUsageFlags]::CrlSign, $true))
$rootRequest.CertificateExtensions.Add([System.Security.Cryptography.X509Certificates.X509SubjectKeyIdentifierExtension]::new($rootRequest.PublicKey, $false))
$rootCertificate = $rootRequest.CreateSelfSigned([DateTimeOffset]::Now.AddDays(-2), [DateTimeOffset]::Now.AddDays(90))
$intermediateRsa = [System.Security.Cryptography.RSA]::Create(2048)
$intermediateRequest = [System.Security.Cryptography.X509Certificates.CertificateRequest]::new(
    'CN=APC P15 Test Issuer', $intermediateRsa,
    [System.Security.Cryptography.HashAlgorithmName]::SHA256,
    [System.Security.Cryptography.RSASignaturePadding]::Pkcs1
)
$intermediateRequest.CertificateExtensions.Add([System.Security.Cryptography.X509Certificates.X509BasicConstraintsExtension]::new($true, $true, 0, $true))
$intermediateRequest.CertificateExtensions.Add([System.Security.Cryptography.X509Certificates.X509KeyUsageExtension]::new(
    [System.Security.Cryptography.X509Certificates.X509KeyUsageFlags]::KeyCertSign -bor [System.Security.Cryptography.X509Certificates.X509KeyUsageFlags]::CrlSign, $true))
$intermediateRequest.CertificateExtensions.Add([System.Security.Cryptography.X509Certificates.X509SubjectKeyIdentifierExtension]::new($intermediateRequest.PublicKey, $false))
$intermediatePublicCertificate = $intermediateRequest.Create($rootCertificate, [DateTimeOffset]::Now.AddDays(-1), [DateTimeOffset]::Now.AddDays(60), [byte[]]@(1, 2, 3, 4))
$intermediateCertificate = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::CopyWithPrivateKey($intermediatePublicCertificate, $intermediateRsa)
$intermediatePublicCertificate.Dispose()
$request = [System.Security.Cryptography.X509Certificates.CertificateRequest]::new(
    'CN=APC P15 Generator Test', $rsa,
    [System.Security.Cryptography.HashAlgorithmName]::SHA256,
    [System.Security.Cryptography.RSASignaturePadding]::Pkcs1
)
$request.CertificateExtensions.Add([System.Security.Cryptography.X509Certificates.X509SubjectKeyIdentifierExtension]::new($request.PublicKey, $false))
$leafPublicCertificate = $request.Create($intermediateCertificate, [DateTimeOffset]::Now.AddHours(-12), [DateTimeOffset]::Now.AddDays(30), [byte[]]@(5, 6, 7, 8))
$certificate = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::CopyWithPrivateKey($leafPublicCertificate, $rsa)
$leafPublicCertificate.Dispose()
$path = Join-Path ([IO.Path]::GetTempPath()) ('apc-p15-generation-' + [guid]::NewGuid().ToString('N') + '.p15')
try {
    $null = New-ApcP15File -Certificate $certificate -AdditionalCertificates @($intermediateCertificate, $rootCertificate) -Path $path
    $aFile = [IO.File]::ReadAllBytes($path)
    if ($aFile.Length -le 228 -or [BitConverter]::ToUInt32($aFile, 0) -ne 1 -or [BitConverter]::ToUInt32($aFile, 4) -ne 1) {
        throw 'Generated APC P15 header is invalid.'
    }
    $sHeaderToolVersion = [Text.Encoding]::ASCII.GetString($aFile, 8, 23)
    if ($sHeaderToolVersion -ne 'NMCSecurityWizardCLI101') { throw "Unexpected APC P15 header tool version: $sHeaderToolVersion." }
    if ([BitConverter]::ToUInt32($aFile, 216) -ne ($aFile.Length - 228)) { throw 'Generated APC P15 payload length is incorrect.' }
    $aPayload = [byte[]]$aFile[228..($aFile.Length - 1)]
    $iPayloadCrc = [int](Get-TestCrc16Xmodem $aPayload)
    if ($iPayloadCrc -ge 0x8000) { $iPayloadCrc -= 0x10000 }
    if ([BitConverter]::ToInt32($aFile, 220) -ne $iPayloadCrc) { throw 'Generated APC P15 payload checksum is incorrect.' }
    $iHeaderCrc = [int](Get-TestCrc16Xmodem ([byte[]]$aFile[0..223]))
    if ($iHeaderCrc -ge 0x8000) { $iHeaderCrc -= 0x10000 }
    if ([BitConverter]::ToInt32($aFile, 224) -ne $iHeaderCrc) { throw 'Generated APC P15 header checksum is incorrect.' }
    if ((Get-TestCrc16Xmodem ([Text.Encoding]::ASCII.GetBytes('123456789'))) -ne 0x31c3) { throw 'CRC-16/XMODEM test vector failed.' }

    $aFound = @(Get-CertificateFromPkcs15 -Data $aPayload)
    try {
        if ($aFound.Count -ne 3 -or $aFound[0].Thumbprint -ne $certificate.Thumbprint -or
            $aFound[1].Thumbprint -ne $intermediateCertificate.Thumbprint -or $aFound[2].Thumbprint -ne $rootCertificate.Thumbprint -or
            $aFound[0].HasPrivateKey -or $aFound[1].HasPrivateKey -or $aFound[2].HasPrivateKey) {
            throw 'Generated P15 certificate object is invalid.'
        }
    } finally { foreach ($oFound in $aFound) { $oFound.Dispose() } }

    $oCertTestContentInfo = Read-DerElement -Data $aPayload -Offset 0
    $aCertTestContentInfoFields = @(Get-DerChildren -Data $aPayload -Parent $oCertTestContentInfo)
    $aCertTestExplicit = @(Get-DerChildren -Data $aPayload -Parent $aCertTestContentInfoFields[1])
    $aCertTestP15Content = @(Get-DerChildren -Data $aPayload -Parent $aCertTestExplicit[0])
    $aCertTestGroups = @(Get-DerChildren -Data $aPayload -Parent $aCertTestP15Content[1])
    $aCertificateGroup = @($aCertTestGroups | Where-Object Tag -eq 0xa4)[0]
    $aCertificateContainer = @(Get-DerChildren -Data $aPayload -Parent $aCertificateGroup)
    $aCertificateObjects = @(Get-DerChildren -Data $aPayload -Parent $aCertificateContainer[0])
    if ($aCertificateObjects.Count -ne 3) { throw 'The P15 certificate container does not hold the complete chain.' }
    $aLeafFields = @(Get-DerChildren -Data $aPayload -Parent $aCertificateObjects[0])
    $aLeafAttributes = @(Get-DerChildren -Data $aPayload -Parent $aLeafFields[1])
    $oImplicitTrust = @($aLeafAttributes | Where-Object Tag -eq 0x83)
    if ($oImplicitTrust.Count -ne 1 -or $aPayload[$oImplicitTrust[0].ContentStart] -ne 0xff) {
        throw 'The leaf certificate is missing cryptlib implicitTrust TRUE.'
    }
    foreach ($iChainIndex in @(1, 2)) {
        $aChainFields = @(Get-DerChildren -Data $aPayload -Parent $aCertificateObjects[$iChainIndex])
        $aChainAttributes = @(Get-DerChildren -Data $aPayload -Parent $aChainFields[1])
        if (@($aChainAttributes | Where-Object { $_.Tag -eq 0x01 -and $aPayload[$_.ContentStart] -eq 0xff }).Count -ne 1) {
            throw "Chain certificate $iChainIndex is not marked as a CA."
        }
    }

    $oContentInfo = Read-DerElement -Data $aPayload -Offset 0
    $aContentInfo = @(Get-DerChildren -Data $aPayload -Parent $oContentInfo)
    $aExplicitContent = @(Get-DerChildren -Data $aPayload -Parent $aContentInfo[1])
    $aP15Content = @(Get-DerChildren -Data $aPayload -Parent $aExplicitContent[0])
    $aObjectGroups = @(Get-DerChildren -Data $aPayload -Parent $aP15Content[1])
    $aPrivateKeyGroup = @(Get-DerChildren -Data $aPayload -Parent $aObjectGroups[0])
    $aPrivateKeyObject = @(Get-DerChildren -Data $aPayload -Parent $aPrivateKeyGroup[0])
    $aPrivateKeyFields = @(Get-DerChildren -Data $aPayload -Parent $aPrivateKeyObject[0])
    if ($aPrivateKeyFields[2].Tag -ne 0xa0) { throw 'Private-key PKCS#15 subclass identifiers are missing.' }
    $aPrivateKeySubclass = @(Get-DerChildren -Data $aPayload -Parent $aPrivateKeyFields[2])
    $aPrivateKeyIdentifiers = @(Get-DerChildren -Data $aPayload -Parent $aPrivateKeySubclass[0])
    if ($aPrivateKeySubclass.Count -ne 1 -or $aPrivateKeySubclass[0].Tag -ne 0x30 -or
        $aPrivateKeyIdentifiers.Count -ne 1 -or $aPrivateKeyIdentifiers[0].Tag -ne 0xa0) {
        throw 'Private-key key-ID attributes do not match cryptlib PKCS#15 structure.'
    }
    $aKeyIdEntries = @(Get-DerChildren -Data $aPayload -Parent $aPrivateKeyIdentifiers[0])
    if ($aKeyIdEntries.Count -lt 1 -or $aKeyIdEntries[0].Tag -ne 0x30) { throw 'Private-key Subject Key Identifier entry is missing.' }
    $aKeyAttributes = @(Get-DerChildren -Data $aPayload -Parent $aPrivateKeyFields[1])
    if ($aKeyAttributes[-1].Tag -ne 0x80) { throw 'Private-key end date must use implicit tag 0.' }
    $aProtectedKey = @(Get-DerChildren -Data $aPayload -Parent ($aPrivateKeyFields | Where-Object Tag -eq 0xa1 | Select-Object -First 1))
    $aProtectedValue = @(Get-DerChildren -Data $aPayload -Parent $aProtectedKey[0])
    $aEnvelope = @(Get-DerChildren -Data $aPayload -Parent $aProtectedValue[0])
    if ($aEnvelope.Count -ne 4 -or $aEnvelope[0].Tag -ne 0x02) { throw 'Invalid implicitly tagged authenticated envelope.' }
    $aRecipientSet = @(Get-DerChildren -Data $aPayload -Parent $aEnvelope[1])
    $aPasswordRecipient = @(Get-DerChildren -Data $aPayload -Parent $aRecipientSet[0])
    $aKdfAlgorithm = @(Get-DerChildren -Data $aPayload -Parent $aPasswordRecipient[1])
    if ($aKdfAlgorithm.Count -ne 2 -or $aKdfAlgorithm[0].Tag -ne 0x06) { throw 'Invalid implicitly tagged key derivation algorithm.' }
    $aKdfParams = @(Get-DerChildren -Data $aPayload -Parent $aKdfAlgorithm[1])
    $iIterations = 0
    foreach ($iByte in $aPayload[$aKdfParams[1].ContentStart..($aKdfParams[1].End - 1)]) { $iIterations = ($iIterations * 256) + $iByte }
    if ($iIterations -ne 5000) { throw 'Unexpected APC key-encryption iteration count.' }
    $aKekSalt = [byte[]]$aPayload[$aKdfParams[0].ContentStart..($aKdfParams[0].End - 1)]
    $aWrapAlgorithm = @(Get-DerChildren -Data $aPayload -Parent $aPasswordRecipient[2])
    $aWrapParams = @(Get-DerChildren -Data $aPayload -Parent $aWrapAlgorithm[1])
    $aCekIv = [byte[]]$aPayload[$aWrapParams[1].ContentStart..($aWrapParams[1].End - 1)]
    $aEncryptedCek = [byte[]]$aPayload[$aPasswordRecipient[3].ContentStart..($aPasswordRecipient[3].End - 1)]
    $aKek = Get-TestPbkdf2 -Password ([Text.Encoding]::ASCII.GetBytes('user')) -Salt $aKekSalt -Iterations 5000 -Length 24 -Hash SHA256
    $iLastBlock = $aEncryptedCek.Length - 8
    $aPriorBlock = [byte[]]$aEncryptedCek[($iLastBlock - 8)..($iLastBlock - 1)]
    $aLastBlock = [byte[]]$aEncryptedCek[$iLastBlock..($aEncryptedCek.Length - 1)]
    $aSecondPassIv = Invoke-Test3Des -Key $aKek -Iv $aPriorBlock -Data $aLastBlock -Decrypt
    $aFirstPass = Invoke-Test3Des -Key $aKek -Iv $aSecondPassIv -Data $aEncryptedCek -Decrypt
    $aWrappedCek = Invoke-Test3Des -Key $aKek -Iv $aCekIv -Data $aFirstPass -Decrypt
    if ($aWrappedCek[0] -ne 16 -or $aWrappedCek[1] -ne (255 - $aWrappedCek[4]) -or
        $aWrappedCek[2] -ne (255 - $aWrappedCek[5]) -or $aWrappedCek[3] -ne (255 - $aWrappedCek[6])) {
        throw 'Generated APC encrypted content key cannot be unwrapped.'
    }
    $aCek = [byte[]]$aWrappedCek[4..19]

    $aEncryptedContentInfo = @(Get-DerChildren -Data $aPayload -Parent $aEnvelope[2])
    $aContentAlgorithm = @(Get-DerChildren -Data $aPayload -Parent $aEncryptedContentInfo[1])
    $aContentAlgorithmParams = @(Get-DerChildren -Data $aPayload -Parent $aContentAlgorithm[1])
    $aContentCipher = @(Get-DerChildren -Data $aPayload -Parent $aContentAlgorithmParams[0])
    $aContentIv = [byte[]]$aPayload[$aContentCipher[1].ContentStart..($aContentCipher[1].End - 1)]
    $aEncryptedPrivateKey = [byte[]]$aPayload[$aEncryptedContentInfo[2].ContentStart..($aEncryptedContentInfo[2].End - 1)]
    $aMac = [byte[]]$aPayload[$aEnvelope[3].ContentStart..($aEnvelope[3].End - 1)]

    $aMacKey = Get-TestPbkdf2 -Password $aCek -Salt ([Text.Encoding]::ASCII.GetBytes('authentication')) -Iterations 1 -Length 32 -Hash SHA1
    $oMac = New-Object System.Security.Cryptography.HMACSHA256
    try {
        $oMac.Key = $aMacKey
        $aExpectedMac = $oMac.ComputeHash([byte[]]($aEncryptedContentInfo[1].Encoded + $aEncryptedPrivateKey))
    } finally { $oMac.Dispose() }
    if ([Convert]::ToBase64String($aExpectedMac) -ne [Convert]::ToBase64String($aMac)) { throw 'Generated APC P15 authentication code is invalid.' }

    $aContentKey = Get-TestPbkdf2 -Password $aCek -Salt ([Text.Encoding]::ASCII.GetBytes('encryption')) -Iterations 1 -Length 24 -Hash SHA1
    $aPrivateKeyPadded = Invoke-Test3Des -Key $aContentKey -Iv $aContentIv -Data $aEncryptedPrivateKey -Decrypt
    $iPadding = [int]$aPrivateKeyPadded[$aPrivateKeyPadded.Length - 1]
    if ($iPadding -lt 1 -or $iPadding -gt 8) { throw 'Generated APC private-key padding is invalid.' }
    $aPrivateKeyDer = [byte[]]$aPrivateKeyPadded[0..($aPrivateKeyPadded.Length - $iPadding - 1)]
    $oPrivateKeyDer = Read-DerElement -Data $aPrivateKeyDer -Offset 0
    $aPrivateKeyParts = @(Get-DerChildren -Data $aPrivateKeyDer -Parent $oPrivateKeyDer)
    $oExpectedKey = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($certificate)
    $oExpectedParameters = $oExpectedKey.ExportParameters($true)
    $oExpectedKey.Dispose()
    $aExpectedParts = @($oExpectedParameters.P, $oExpectedParameters.Q, $oExpectedParameters.DP, $oExpectedParameters.DQ, $oExpectedParameters.InverseQ)
    for ($iPart = 0; $iPart -lt 5; $iPart++) {
        $aActual = Get-TestDerIntegerBytes -Data $aPrivateKeyDer -ExplicitElement $aPrivateKeyParts[$iPart]
        $aExpected = [byte[]]$aExpectedParts[$iPart]
        while ($aActual.Length -gt $aExpected.Length -and $aActual[0] -eq 0) { $aActual = [byte[]]$aActual[1..($aActual.Length - 1)] }
        while ($aExpected.Length -gt $aActual.Length -and $aExpected[0] -eq 0) { $aExpected = [byte[]]$aExpected[1..($aExpected.Length - 1)] }
        if ([Convert]::ToBase64String($aActual) -ne [Convert]::ToBase64String($aExpected)) { throw "Generated APC RSA CRT component $iPart does not match the source key." }
    }

    $bOverwriteRejected = $false
    try { New-ApcP15File -Certificate $certificate -Path $path | Out-Null } catch { $bOverwriteRejected = $_.Exception.Message -like '*already exists*' }
    if (-not $bOverwriteRejected) { throw 'Existing P15 destination was not protected from overwrite.' }

    $oSourceParameters = $rsa.ExportParameters($true)
    $aPkcs1Key = New-DerElement -Tag 0x30 -Content ([byte[]](
        (New-DerElement -Tag 0x02 -Content ([byte[]]@(0))) +
        (New-TestDerInteger $oSourceParameters.Modulus) +
        (New-TestDerInteger $oSourceParameters.Exponent) +
        (New-TestDerInteger $oSourceParameters.D) +
        (New-TestDerInteger $oSourceParameters.P) +
        (New-TestDerInteger $oSourceParameters.Q) +
        (New-TestDerInteger $oSourceParameters.DP) +
        (New-TestDerInteger $oSourceParameters.DQ) +
        (New-TestDerInteger $oSourceParameters.InverseQ)
    ))
    $sPrivateKeyPem = "-----BEGIN RSA PRIVATE KEY-----`n" + [regex]::Replace([Convert]::ToBase64String($aPkcs1Key), '.{1,64}', { param($match) $match.Value + "`n" }) + "-----END RSA PRIVATE KEY-----`n"
    $sKeyPath = Join-Path ([IO.Path]::GetTempPath()) ('apc-p15-key-' + [guid]::NewGuid().ToString('N') + '.pem')
    $sPublicP15Path = Join-Path ([IO.Path]::GetTempPath()) ('apc-p15-public-' + [guid]::NewGuid().ToString('N') + '.p15')
    $sRawP15Path = Join-Path ([IO.Path]::GetTempPath()) ('apc-p15-raw-' + [guid]::NewGuid().ToString('N') + '.p15')
    $oPublicCertificate = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2(,[byte[]]$certificate.RawData)
    try {
        [IO.File]::WriteAllText($sKeyPath, $sPrivateKeyPem, [Text.Encoding]::ASCII)
        $null = New-ApcP15File -Certificate $oPublicCertificate -PrivateKeyPath $sKeyPath -Path $sPublicP15Path
        $aPublicP15 = Get-ApcP15Content -Data ([IO.File]::ReadAllBytes($sPublicP15Path))
        $aFound = @(Get-CertificateFromPkcs15 -Data $aPublicP15)
        try {
            if ($aFound.Count -ne 1 -or $aFound[0].Thumbprint -ne $certificate.Thumbprint -or $aFound[0].HasPrivateKey) {
                throw 'Direct PEM private-key P15 generation failed.'
            }
        } finally { foreach ($oFound in $aFound) { $oFound.Dispose() } }
        $oRawResult = New-ApcP15File -Certificate $oPublicCertificate -PrivateKeyPath $sKeyPath -Path $sRawP15Path -WithoutApcHeader
        $aRawP15 = [IO.File]::ReadAllBytes($sRawP15Path)
        if ($aRawP15[0] -ne 0x30 -or $oRawResult.Length -ne $aRawP15.Length) { throw 'Raw PKCS#15 output has an invalid header or length.' }
        $aRawCertificates = @(Get-CertificateFromPkcs15 -Data $aRawP15)
        try {
            if ($aRawCertificates.Count -ne 1 -or $aRawCertificates[0].Thumbprint -ne $certificate.Thumbprint) { throw 'Raw PKCS#15 certificate does not match the source.' }
        } finally { foreach ($oFound in $aRawCertificates) { $oFound.Dispose() } }
    } finally {
        $oPublicCertificate.Dispose()
        if (Test-Path -LiteralPath $sKeyPath) { Remove-Item -LiteralPath $sKeyPath -Force }
        if (Test-Path -LiteralPath $sPublicP15Path) { Remove-Item -LiteralPath $sPublicP15Path -Force }
        if (Test-Path -LiteralPath $sRawP15Path) { Remove-Item -LiteralPath $sRawP15Path -Force }
    }
    Write-Output 'APC P15 generation, encryption, key match, certificate and CRC tests passed.'
} finally {
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
    $certificate.Dispose()
    $intermediateCertificate.Dispose()
    $rootCertificate.Dispose()
    $intermediateRsa.Dispose()
    $rootRsa.Dispose()
    $rsa.Dispose()
}