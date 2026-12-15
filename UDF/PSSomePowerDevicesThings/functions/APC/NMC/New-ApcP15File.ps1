function New-ApcP15File {
    <#
    .SYNOPSIS
        Creates a legacy APC NMC2 P15 file from an RSA certificate with private key.
    .DESCRIPTION
        The APC format encrypts the private key using a device-compatible fixed password.
        Treat the resulting P15 file as a private-key file and protect it accordingly.
        This implementation supports RSA keys of 1024, 2048, or 3072 bits.
    .PARAMETER Certificate
        X509 certificate. It can contain the private key or be paired with PrivateKeyPath.
    .PARAMETER PrivateKeyPath
        Optional existing RSA private-key PEM file. Use this when the key was generated before the PFX.
    .PARAMETER KeyPassphrase
        Optional passphrase for PrivateKeyPath.
    .PARAMETER Path
        Destination path for the APC P15 file.
    .PARAMETER Force
        Overwrite an existing destination file.
    .PARAMETER WithoutApcHeader
        Write raw PKCS#15 content without the APC header for an explicitly selected diagnostic attempt.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    Param(
        [Parameter(Mandatory)]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$Certificate,
        [System.Security.Cryptography.X509Certificates.X509Certificate2[]]$AdditionalCertificates = @(),
        [string]$PrivateKeyPath,
        [object]$KeyPassphrase,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,
        [switch]$Force,
        [switch]$WithoutApcHeader
    )

    if (-not $Certificate.HasPrivateKey -and -not $PrivateKeyPath) { throw 'The certificate has no private key; provide PrivateKeyPath.' }
    $oRsa = $null
    $oPublicRsa = $null
    $oRandom = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $aSensitive = [System.Collections.Generic.List[byte[]]]::new()
    try {
        if ($PrivateKeyPath) {
            $oImportedPrivateKey = Import-CryptoPrivateKey -Path $PrivateKeyPath -Passphrase $KeyPassphrase -ErrorAction Stop
            if ($null -eq $oImportedPrivateKey.N -or $null -eq $oImportedPrivateKey.E -or
                $null -eq $oImportedPrivateKey.D -or $null -eq $oImportedPrivateKey.P -or
                $null -eq $oImportedPrivateKey.Q -or $null -eq $oImportedPrivateKey.DP -or
                $null -eq $oImportedPrivateKey.DQ -or $null -eq $oImportedPrivateKey.QInv) {
                throw 'PrivateKeyPath must contain an RSA private key in PEM format.'
            }
            $aBigIntegerToBytes = {
                Param([System.Numerics.BigInteger]$Value)
                $aBytes = $Value.ToByteArray()
                while ($aBytes.Length -gt 1 -and $aBytes[$aBytes.Length - 1] -eq 0) {
                    $aBytes = [byte[]]$aBytes[0..($aBytes.Length - 2)]
                }
                [Array]::Reverse($aBytes)
                return ,$aBytes
            }
            $oParameters = [System.Security.Cryptography.RSAParameters]::new()
            $oParameters.Modulus = & $aBigIntegerToBytes $oImportedPrivateKey.N
            $oParameters.Exponent = & $aBigIntegerToBytes $oImportedPrivateKey.E
            $oParameters.D = & $aBigIntegerToBytes $oImportedPrivateKey.D
            $oParameters.P = & $aBigIntegerToBytes $oImportedPrivateKey.P
            $oParameters.Q = & $aBigIntegerToBytes $oImportedPrivateKey.Q
            $oParameters.DP = & $aBigIntegerToBytes $oImportedPrivateKey.DP
            $oParameters.DQ = & $aBigIntegerToBytes $oImportedPrivateKey.DQ
            $oParameters.InverseQ = & $aBigIntegerToBytes $oImportedPrivateKey.QInv
            $iKeyBits = ($oParameters.Modulus.Length - 1) * 8
            $iLeadingByte = [int]$oParameters.Modulus[0]
            while ($iLeadingByte -gt 0) { $iKeyBits++; $iLeadingByte = $iLeadingByte -shr 1 }
        } else {
            $oRsa = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($Certificate)
            if ($null -eq $oRsa) { throw 'The certificate private key is not RSA.' }
            $iKeyBits = $oRsa.KeySize
            $oParameters = $oRsa.ExportParameters($true)
        }
        if ($iKeyBits -notin @(1024, 2048, 3072)) { throw "Unsupported APC NMC2 RSA key size: $iKeyBits." }
        foreach ($aPart in @($oParameters.D, $oParameters.P, $oParameters.Q, $oParameters.DP, $oParameters.DQ, $oParameters.InverseQ)) {
            if ($null -eq $aPart -or $aPart.Length -eq 0) { throw 'The RSA private key is not exportable.' }
            $aSensitive.Add($aPart)
        }

        $oPublicRsa = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPublicKey($Certificate)
        if ($null -eq $oPublicRsa) { throw 'The certificate public key is not RSA.' }
        $oPublicParameters = $oPublicRsa.ExportParameters($false)
        if ([Convert]::ToBase64String($oPublicParameters.Modulus) -ne [Convert]::ToBase64String($oParameters.Modulus) -or
            [Convert]::ToBase64String($oPublicParameters.Exponent) -ne [Convert]::ToBase64String($oParameters.Exponent)) {
            throw 'The certificate and private key do not match.'
        }

        $aMakeInteger = {
            Param([long]$Number)
            $aBytes = [BitConverter]::GetBytes($Number)
            [Array]::Reverse($aBytes)
            while ($aBytes.Length -gt 1 -and $aBytes[0] -eq 0 -and ($aBytes[1] -band 0x80) -eq 0) {
                $aBytes = [byte[]]$aBytes[1..($aBytes.Length - 1)]
            }
            if (($aBytes[0] -band 0x80) -ne 0) { $aBytes = [byte[]]@([byte]0) + $aBytes }
            return ,(New-DerElement -Tag 0x02 -Content $aBytes)
        }
        $aMakePositiveInteger = {
            Param([byte[]]$Bytes)
            $iStart = 0
            while ($iStart -lt ($Bytes.Length - 1) -and $Bytes[$iStart] -eq 0) { $iStart++ }
            $aValue = [byte[]]$Bytes[$iStart..($Bytes.Length - 1)]
            if (($aValue[0] -band 0x80) -ne 0) { $aValue = [byte[]]@([byte]0) + $aValue }
            return ,(New-DerElement -Tag 0x02 -Content $aValue)
        }
        $aMakeBitString = {
            Param([string]$Bits)
            $iUnused = (8 - ($Bits.Length % 8)) % 8
            $aValue = New-Object byte[] ([int][Math]::Ceiling($Bits.Length / 8.0))
            for ($iBit = 0; $iBit -lt $Bits.Length; $iBit++) {
                if ($Bits[$iBit] -eq '1') { $aValue[[int][Math]::Floor($iBit / 8)] = $aValue[[int][Math]::Floor($iBit / 8)] -bor (1 -shl (7 - ($iBit % 8))) }
            }
            return ,(New-DerElement -Tag 0x03 -Content ([byte[]]@([byte]$iUnused) + $aValue))
        }
        $aMakeTime = {
            Param([datetime]$Time)
            $sTime = $Time.ToUniversalTime().ToString('yyyyMMddHHmmssZ', [Globalization.CultureInfo]::InvariantCulture)
            return ,(New-DerElement -Tag 0x18 -Content ([Text.Encoding]::ASCII.GetBytes($sTime)))
        }
        $aMakeOid = { Param([byte[]]$Value) return ,(New-DerElement -Tag 0x06 -Content $Value) }
        $aSequence = {
            Param([object[]]$Values)
            $oBytes = [System.Collections.Generic.List[byte]]::new()
            foreach ($aValue in $Values) { $oBytes.AddRange([byte[]]$aValue) }
            return ,(New-DerElement -Tag 0x30 -Content $oBytes.ToArray())
        }
        $aExplicit = { Param([byte]$Tag, [byte[]]$Value) return ,(New-DerElement -Tag $Tag -Content $Value) }
        $aImplicit = {
            Param([byte]$Tag, [byte[]]$Value)
            $oElement = Read-DerElement -Data $Value -Offset 0
            if ($oElement.End -ne $Value.Length) { throw 'Expected one complete DER element.' }
            $aContent = if ($oElement.Length -gt 0) { [byte[]]$Value[$oElement.ContentStart..($oElement.End - 1)] } else { [byte[]]@() }
            return ,(New-DerElement -Tag $Tag -Content $aContent)
        }

        $oCertOuter = Read-DerElement -Data $Certificate.RawData -Offset 0
        $aCertOuter = @(Get-DerChildren -Data $Certificate.RawData -Parent $oCertOuter)
        if ($oCertOuter.Tag -ne 0x30 -or $aCertOuter.Count -lt 1 -or $aCertOuter[0].Tag -ne 0x30) { throw 'Invalid certificate DER.' }
        $aTbs = @(Get-DerChildren -Data $Certificate.RawData -Parent $aCertOuter[0])
        $iTbsStart = if ($aTbs[0].Tag -eq 0xa0) { 1 } else { 0 }
        $oSerial = $aTbs[$iTbsStart + 0]
        $oIssuer = $aTbs[$iTbsStart + 2]
        $oSubject = $aTbs[$iTbsStart + 4]
        $oSpki = $aTbs[$iTbsStart + 5]
        if ($oSerial.Tag -ne 0x02 -or $oSpki.Tag -ne 0x30) { throw 'Unsupported certificate structure.' }
        $aSpkiFields = @(Get-DerChildren -Data $Certificate.RawData -Parent $oSpki)
        if ($aSpkiFields.Count -ne 2 -or $aSpkiFields[1].Tag -ne 0x03) { throw 'Invalid SubjectPublicKeyInfo.' }
        $aPublicBits = [byte[]]$Certificate.RawData[($aSpkiFields[1].ContentStart + 1)..($aSpkiFields[1].End - 1)]
        $oRsaPublicDer = Read-DerElement -Data $aPublicBits -Offset 0
        $aRsaPublicFields = @(Get-DerChildren -Data $aPublicBits -Parent $oRsaPublicDer)
        if ($oRsaPublicDer.Tag -ne 0x30 -or $aRsaPublicFields.Count -ne 2) { throw 'Invalid RSA public key in certificate.' }

        $oSha1 = [System.Security.Cryptography.SHA1]::Create()
        try { $aObjectId = $oSha1.ComputeHash([byte[]]$oSpki.Encoded) } finally { $oSha1.Dispose() }
        $aKeyId = [byte[]]$aObjectId.Clone()
        $oSubjectKeyIdentifier = @($Certificate.Extensions | Where-Object { $_.Oid.Value -eq '2.5.29.14' } | Select-Object -First 1)
        if ($oSubjectKeyIdentifier.Count -gt 0) {
            $oSubjectKeyIdentifierDer = Read-DerElement -Data ([byte[]]$oSubjectKeyIdentifier[0].RawData) -Offset 0
            if ($oSubjectKeyIdentifierDer.Tag -ne 0x04 -or $oSubjectKeyIdentifierDer.End -ne $oSubjectKeyIdentifier[0].RawData.Length) {
                throw 'Invalid Subject Key Identifier extension.'
            }
            $aKeyId = [byte[]]$oSubjectKeyIdentifier[0].RawData[$oSubjectKeyIdentifierDer.ContentStart..($oSubjectKeyIdentifierDer.End - 1)]
        }
        $aPrivateKeyDer = & $aSequence -Values @(
            (& $aImplicit -Tag 0x83 -Value (& $aMakePositiveInteger -Bytes $oParameters.P)),
            (& $aImplicit -Tag 0x84 -Value (& $aMakePositiveInteger -Bytes $oParameters.Q)),
            (& $aImplicit -Tag 0x85 -Value (& $aMakePositiveInteger -Bytes $oParameters.DP)),
            (& $aImplicit -Tag 0x86 -Value (& $aMakePositiveInteger -Bytes $oParameters.DQ)),
            (& $aImplicit -Tag 0x87 -Value (& $aMakePositiveInteger -Bytes $oParameters.InverseQ))
        )
        $aSensitive.Add($aPrivateKeyDer)

        $aPassword = [Text.Encoding]::ASCII.GetBytes('user')
        $aKekSalt = New-Object byte[] 8
        $aCekIv = New-Object byte[] 8
        $aContentIv = New-Object byte[] 8
        $oRandom.GetBytes($aKekSalt)
        $oRandom.GetBytes($aCekIv)
        $oRandom.GetBytes($aContentIv)
        $aCek = New-Object byte[] 16
        $oRandom.GetBytes($aCek)
        $aSensitive.Add($aCek)

        $aEncrypt3Des = {
            Param([byte[]]$Key, [byte[]]$Iv, [byte[]]$Data)
            if (($Data.Length % 8) -ne 0) { throw '3DES input must be block-aligned.' }
            $oCipher = [System.Security.Cryptography.TripleDES]::Create()
            try {
                $oCipher.Mode = [System.Security.Cryptography.CipherMode]::CBC
                $oCipher.Padding = [System.Security.Cryptography.PaddingMode]::None
                $oTransform = $oCipher.CreateEncryptor($Key, $Iv)
                try { return ,$oTransform.TransformFinalBlock($Data, 0, $Data.Length) }
                finally { $oTransform.Dispose() }
            } finally { $oCipher.Dispose() }
        }
        $aPbkdf2 = {
            Param([byte[]]$PasswordBytes, [byte[]]$Salt, [int]$Iterations, [int]$Length, [ValidateSet('SHA1', 'SHA256')][string]$Hash)
            $oHmac = if ($Hash -eq 'SHA256') { New-Object System.Security.Cryptography.HMACSHA256 } else { New-Object System.Security.Cryptography.HMACSHA1 }
            try {
                $oHmac.Key = $PasswordBytes
                $iHashSize = $oHmac.HashSize / 8
                $aResult = New-Object byte[] $Length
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
                    [Array]::Copy($aBlock, 0, $aResult, $iOffset, $iCopy)
                    $iOffset += $iCopy
                    [Array]::Clear($aU, 0, $aU.Length)
                    [Array]::Clear($aBlock, 0, $aBlock.Length)
                }
                return ,$aResult
            } finally { $oHmac.Dispose() }
        }
        $aKek = & $aPbkdf2 -PasswordBytes $aPassword -Salt $aKekSalt -Iterations 5000 -Length 24 -Hash SHA256
        $aSensitive.Add($aKek)
        $aWrappedCek = [byte[]]@([byte]16, [byte](255 - $aCek[0]), [byte](255 - $aCek[1]), [byte](255 - $aCek[2])) + $aCek
        $iWrapPadding = (24 - ($aWrappedCek.Length % 8)) % 8
        if ($aWrappedCek.Length -lt 16) { $iWrapPadding = 16 - $aWrappedCek.Length }
        if ($iWrapPadding -gt 0) {
            $aWrapPadding = New-Object byte[] $iWrapPadding
            $oRandom.GetBytes($aWrapPadding)
            $aWrappedCek = [byte[]]($aWrappedCek + $aWrapPadding)
        }
        $aSensitive.Add($aWrappedCek)
        $aEncryptedCek = & $aEncrypt3Des -Key $aKek -Iv $aCekIv -Data $aWrappedCek
        $aSecondPassIv = [byte[]]$aEncryptedCek[($aEncryptedCek.Length - 8)..($aEncryptedCek.Length - 1)]
        $aEncryptedCek = & $aEncrypt3Des -Key $aKek -Iv $aSecondPassIv -Data $aEncryptedCek

        $aContentKey = & $aPbkdf2 -PasswordBytes $aCek -Salt ([Text.Encoding]::ASCII.GetBytes('encryption')) -Iterations 1 -Length 24 -Hash SHA1
        $aSensitive.Add($aContentKey)
        $aMacKey = & $aPbkdf2 -PasswordBytes $aCek -Salt ([Text.Encoding]::ASCII.GetBytes('authentication')) -Iterations 1 -Length 32 -Hash SHA1
        $aSensitive.Add($aMacKey)
        $iContentPadding = 8 - ($aPrivateKeyDer.Length % 8)
        $aPaddedPrivateKey = [byte[]]($aPrivateKeyDer + [byte[]](@([byte]$iContentPadding) * $iContentPadding))
        $aSensitive.Add($aPaddedPrivateKey)
        $aEncryptedPrivateKey = & $aEncrypt3Des -Key $aContentKey -Iv $aContentIv -Data $aPaddedPrivateKey

        $aDesOid = [byte[]]@(0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x03, 0x07)
        $aHmacSha256Oid = [byte[]]@(0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x02, 0x09)
        $aPbkdf2Oid = [byte[]]@(0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x05, 0x0c)
        $aPwriKekOid = [byte[]]@(0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x09, 0x10, 0x03, 0x09)
        $aDataOid = [byte[]]@(0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x07, 0x01)
        $aAuthEnc128Oid = [byte[]]@(0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x09, 0x10, 0x03, 0x0f)
        $aNull = [byte[]]@(0x05, 0x00)
        $aHmacAlgorithm = & $aSequence -Values @((& $aMakeOid $aHmacSha256Oid), $aNull)
        $aKdfParameters = & $aSequence -Values @((New-DerElement -Tag 0x04 -Content $aKekSalt), (& $aMakeInteger 5000), $aHmacAlgorithm)
        $aKdfAlgorithm = & $aSequence -Values @((& $aMakeOid $aPbkdf2Oid), $aKdfParameters)
        $aKdfExplicit = & $aImplicit -Tag 0xa0 -Value $aKdfAlgorithm
        $aWrapParameters = & $aSequence -Values @((& $aMakeOid $aDesOid), (New-DerElement -Tag 0x04 -Content $aCekIv))
        $aWrapAlgorithm = & $aSequence -Values @((& $aMakeOid $aPwriKekOid), $aWrapParameters)
        $aPwri = New-DerElement -Tag 0xa3 -Content ([byte[]]((& $aMakeInteger 0) + $aKdfExplicit + $aWrapAlgorithm + (New-DerElement -Tag 0x04 -Content $aEncryptedCek)))
        $aRecipients = New-DerElement -Tag 0x31 -Content $aPwri

        $aContentParameters = & $aSequence -Values @((& $aMakeOid $aDesOid), (New-DerElement -Tag 0x04 -Content $aContentIv))
        $aCipherAlgorithmParameters = & $aSequence -Values @($aContentParameters, $aHmacAlgorithm)
        $aCipherAlgorithm = & $aSequence -Values @((& $aMakeOid $aAuthEnc128Oid), $aCipherAlgorithmParameters)
        $aEncryptedContentInfo = New-DerElement -Tag 0x30 -Content ([byte[]]((& $aMakeOid $aDataOid) + $aCipherAlgorithm + (New-DerElement -Tag 0x80 -Content $aEncryptedPrivateKey)))
        $aMacHmac = New-Object System.Security.Cryptography.HMACSHA256
        try {
            $aMacHmac.Key = $aMacKey
            $aMac = $aMacHmac.ComputeHash([byte[]]($aCipherAlgorithm + $aEncryptedPrivateKey))
        } finally { $aMacHmac.Dispose() }
        $aAuthEnvelope = [byte[]]((& $aMakeInteger 2) + $aRecipients + $aEncryptedContentInfo + (New-DerElement -Tag 0x04 -Content $aMac))

        $sLabel = New-DerElement -Tag 0x0c -Content ([Text.Encoding]::UTF8.GetBytes('Private key'))
        $aCommonObjectAttributes = & $aSequence -Values @($sLabel)
        $aCommonKeyAttributes = & $aSequence -Values @(
            (New-DerElement -Tag 0x04 -Content $aObjectId),
            (& $aMakeBitString '1110001'),
            (& $aMakeBitString '1011'),
            (& $aMakeTime $Certificate.NotBefore),
            (& $aImplicit -Tag 0x80 -Value (& $aMakeTime $Certificate.NotAfter))
        )
        $aProtectedKey = New-DerElement -Tag 0xa1 -Content (& $aSequence -Values @(
            (New-DerElement -Tag 0xa4 -Content $aAuthEnvelope)
        ))

        $aKeyIdTypes = [System.Collections.Generic.List[byte[]]]::new()
        $aIdTwo = & $aSequence -Values @((& $aMakeInteger 2), (New-DerElement -Tag 0x04 -Content $aKeyId))
        $aKeyIdTypes.Add($aIdTwo)
        $oSha1 = [System.Security.Cryptography.SHA1]::Create()
        try {
            $aIssuerSerial = & $aSequence -Values @([byte[]]$oIssuer.Encoded, [byte[]]$oSerial.Encoded)
            $aKeyIdTypes.Add((& $aSequence -Values @((& $aMakeInteger 3), (New-DerElement -Tag 0x04 -Content ($oSha1.ComputeHash($aIssuerSerial))))))
            $aKeyIdTypes.Add((& $aSequence -Values @((& $aMakeInteger 6), (New-DerElement -Tag 0x04 -Content ($oSha1.ComputeHash([byte[]]$oIssuer.Encoded))))))
            $aKeyIdTypes.Add((& $aSequence -Values @((& $aMakeInteger 7), (New-DerElement -Tag 0x04 -Content ($oSha1.ComputeHash([byte[]]$oSubject.Encoded))))))
            $aModulus = [byte[]]$oParameters.Modulus
            $aKeyIdTypes.Add((& $aSequence -Values @((& $aMakeInteger 8), (New-DerElement -Tag 0x04 -Content ([byte[]]$aModulus[($aModulus.Length - 8)..($aModulus.Length - 1)])))))

            $aMpi = {
                Param([byte[]]$Value)
                $iFirst = 0
                while ($iFirst -lt ($Value.Length - 1) -and $Value[$iFirst] -eq 0) { $iFirst++ }
                $aMagnitude = [byte[]]$Value[$iFirst..($Value.Length - 1)]
                $iBits = ($aMagnitude.Length - 1) * 8
                $iTop = [int]$aMagnitude[0]
                while ($iTop -gt 0) { $iBits++; $iTop = $iTop -shr 1 }
                $aBitLength = [BitConverter]::GetBytes([uint16]$iBits)
                [Array]::Reverse($aBitLength)
                return ,([byte[]]($aBitLength + $aMagnitude))
            }
            $iUnixTime = [int][DateTimeOffset]::new($Certificate.NotBefore.ToUniversalTime()).ToUnixTimeSeconds()
            $aTimeBytes = [BitConverter]::GetBytes([uint32]$iUnixTime)
            [Array]::Reverse($aTimeBytes)
            $aPgpPacket = [byte[]]@([byte]4) + $aTimeBytes + [byte[]]@([byte]1) + (& $aMpi $oParameters.Modulus) + (& $aMpi $oParameters.Exponent)
            $aPgpInput = [byte[]]@([byte]0x99, [byte](($aPgpPacket.Length -shr 8) -band 0xff), [byte]($aPgpPacket.Length -band 0xff)) + $aPgpPacket
            $aPgpFingerprint = $oSha1.ComputeHash($aPgpInput)
            $aKeyIdTypes.Add((& $aSequence -Values @((& $aMakeInteger 9), (New-DerElement -Tag 0x04 -Content ([byte[]]$aPgpFingerprint[12..19])))))
        } finally { $oSha1.Dispose() }
        $oKeyIdBytes = [System.Collections.Generic.List[byte]]::new()
        foreach ($aKeyIdType in $aKeyIdTypes) { $oKeyIdBytes.AddRange($aKeyIdType) }
        $aKeyIdList = New-DerElement -Tag 0xa2 -Content $oKeyIdBytes.ToArray()
        $oBasicConstraints = @($Certificate.Extensions | Where-Object { $_.Oid.Value -eq '2.5.29.19' } | Select-Object -First 1)
        $bCertificateAuthority = $false
        if ($oBasicConstraints.Count -gt 0) {
            $bCertificateAuthority = [System.Security.Cryptography.X509Certificates.X509BasicConstraintsExtension]::new(
                $oBasicConstraints[0], $oBasicConstraints[0].Critical).CertificateAuthority
        }
        $aCertificateAttributes = [System.Collections.Generic.List[byte[]]]::new()
        $aCertificateAttributes.Add((New-DerElement -Tag 0x04 -Content $aObjectId))
        if ($bCertificateAuthority) { $aCertificateAttributes.Add([byte[]]@(0x01, 0x01, 0xff)) }
        $aCertificateAttributes.Add($aKeyIdList)
        $aCertificateAttributes.Add((New-DerElement -Tag 0x83 -Content ([byte[]]@(0xff))))
        $aCertificateAttributes.Add((& $aMakeTime $Certificate.NotBefore))
        $aCertificateAttributes.Add((& $aImplicit -Tag 0x84 -Value (& $aMakeTime $Certificate.NotAfter)))
        $aCertIdentifiers = & $aSequence -Values $aCertificateAttributes.ToArray()
        $aCertificateValue = New-DerElement -Tag 0xa1 -Content (& $aSequence -Values @(
            (New-DerElement -Tag 0xa0 -Content ([byte[]]$Certificate.RawData))
        ))
        $aCertificateObject = New-DerElement -Tag 0x30 -Content ([byte[]]($aCommonObjectAttributes + $aCertIdentifiers + $aCertificateValue))

        $aBuildChainCertificateObject = {
            Param([System.Security.Cryptography.X509Certificates.X509Certificate2]$ChainCertificate)
            $aChainRaw = [byte[]]$ChainCertificate.RawData
            $oChainOuter = Read-DerElement -Data $aChainRaw -Offset 0
            $aChainOuterFields = @(Get-DerChildren -Data $aChainRaw -Parent $oChainOuter)
            $aChainTbs = @(Get-DerChildren -Data $aChainRaw -Parent $aChainOuterFields[0])
            $iChainTbsStart = if ($aChainTbs[0].Tag -eq 0xa0) { 1 } else { 0 }
            $oChainSerial = $aChainTbs[$iChainTbsStart]
            $oChainIssuer = $aChainTbs[$iChainTbsStart + 2]
            $oChainSubject = $aChainTbs[$iChainTbsStart + 4]
            $oChainSpki = $aChainTbs[$iChainTbsStart + 5]
            if ($oChainOuter.Tag -ne 0x30 -or $oChainSerial.Tag -ne 0x02 -or $oChainSpki.Tag -ne 0x30) {
                throw "Invalid certificate DER in chain: $($ChainCertificate.Subject)."
            }
            $oChainSha1 = [System.Security.Cryptography.SHA1]::Create()
            $oChainRsa = $null
            try {
                $aChainObjectId = $oChainSha1.ComputeHash([byte[]]$oChainSpki.Encoded)
                $aChainKeyId = [byte[]]$aChainObjectId.Clone()
                $oChainSki = @($ChainCertificate.Extensions | Where-Object { $_.Oid.Value -eq '2.5.29.14' } | Select-Object -First 1)
                if ($oChainSki.Count -gt 0) {
                    $oChainSkiDer = Read-DerElement -Data ([byte[]]$oChainSki[0].RawData) -Offset 0
                    if ($oChainSkiDer.Tag -ne 0x04 -or $oChainSkiDer.End -ne $oChainSki[0].RawData.Length) {
                        throw "Invalid Subject Key Identifier in chain certificate: $($ChainCertificate.Subject)."
                    }
                    $aChainKeyId = [byte[]]$oChainSki[0].RawData[$oChainSkiDer.ContentStart..($oChainSkiDer.End - 1)]
                }

                $aChainKeyIds = [System.Collections.Generic.List[byte[]]]::new()
                $aChainKeyIds.Add((& $aSequence -Values @((& $aMakeInteger 2), (New-DerElement -Tag 0x04 -Content $aChainKeyId))))
                $aChainIssuerSerial = & $aSequence -Values @([byte[]]$oChainIssuer.Encoded, [byte[]]$oChainSerial.Encoded)
                $aChainKeyIds.Add((& $aSequence -Values @((& $aMakeInteger 3), (New-DerElement -Tag 0x04 -Content ($oChainSha1.ComputeHash($aChainIssuerSerial))))))
                $aChainKeyIds.Add((& $aSequence -Values @((& $aMakeInteger 6), (New-DerElement -Tag 0x04 -Content ($oChainSha1.ComputeHash([byte[]]$oChainIssuer.Encoded))))))
                $aChainKeyIds.Add((& $aSequence -Values @((& $aMakeInteger 7), (New-DerElement -Tag 0x04 -Content ($oChainSha1.ComputeHash([byte[]]$oChainSubject.Encoded))))))

                $oChainRsa = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPublicKey($ChainCertificate)
                if ($oChainRsa) {
                    $aChainPublicParameters = $oChainRsa.ExportParameters($false)
                    $aChainModulus = [byte[]]$aChainPublicParameters.Modulus
                    $aChainKeyIds.Add((& $aSequence -Values @((& $aMakeInteger 8), (New-DerElement -Tag 0x04 -Content ([byte[]]$aChainModulus[($aChainModulus.Length - 8)..($aChainModulus.Length - 1)])))))
                    $aChainMpi = {
                        Param([byte[]]$Value)
                        $iFirst = 0
                        while ($iFirst -lt ($Value.Length - 1) -and $Value[$iFirst] -eq 0) { $iFirst++ }
                        $aMagnitude = [byte[]]$Value[$iFirst..($Value.Length - 1)]
                        $iBits = ($aMagnitude.Length - 1) * 8
                        $iTop = [int]$aMagnitude[0]
                        while ($iTop -gt 0) { $iBits++; $iTop = $iTop -shr 1 }
                        $aBitLength = [BitConverter]::GetBytes([uint16]$iBits)
                        [Array]::Reverse($aBitLength)
                        return ,([byte[]]($aBitLength + $aMagnitude))
                    }
                    $iChainUnixTime = [int][DateTimeOffset]::new($ChainCertificate.NotBefore.ToUniversalTime()).ToUnixTimeSeconds()
                    $aChainTimeBytes = [BitConverter]::GetBytes([uint32]$iChainUnixTime)
                    [Array]::Reverse($aChainTimeBytes)
                    $aChainPgpPacket = [byte[]]@([byte]4) + $aChainTimeBytes + [byte[]]@([byte]1) + (& $aChainMpi $aChainPublicParameters.Modulus) + (& $aChainMpi $aChainPublicParameters.Exponent)
                    $aChainPgpInput = [byte[]]@([byte]0x99, [byte](($aChainPgpPacket.Length -shr 8) -band 0xff), [byte]($aChainPgpPacket.Length -band 0xff)) + $aChainPgpPacket
                    $aChainPgpFingerprint = $oChainSha1.ComputeHash($aChainPgpInput)
                    $aChainKeyIds.Add((& $aSequence -Values @((& $aMakeInteger 9), (New-DerElement -Tag 0x04 -Content ([byte[]]$aChainPgpFingerprint[12..19])))))
                }

                $aChainIdentifierContent = [System.Collections.Generic.List[byte]]::new()
                foreach ($aIdentifier in $aChainKeyIds) { $aChainIdentifierContent.AddRange([byte[]]$aIdentifier) }
                $aChainIdentifiers = New-DerElement -Tag 0xa2 -Content $aChainIdentifierContent.ToArray()
                $aChainAttributes = [System.Collections.Generic.List[byte[]]]::new()
                $aChainAttributes.Add((New-DerElement -Tag 0x04 -Content $aChainObjectId))
                $oChainBasicConstraints = @($ChainCertificate.Extensions | Where-Object { $_.Oid.Value -eq '2.5.29.19' } | Select-Object -First 1)
                if ($oChainBasicConstraints.Count -gt 0) {
                    $bChainIsCa = [System.Security.Cryptography.X509Certificates.X509BasicConstraintsExtension]::new(
                        $oChainBasicConstraints[0], $oChainBasicConstraints[0].Critical).CertificateAuthority
                    if ($bChainIsCa) { $aChainAttributes.Add([byte[]]@(0x01, 0x01, 0xff)) }
                }
                $aChainAttributes.Add($aChainIdentifiers)
                $aChainAttributes.Add((& $aMakeTime $ChainCertificate.NotBefore))
                $aChainAttributes.Add((& $aImplicit -Tag 0x84 -Value (& $aMakeTime $ChainCertificate.NotAfter)))
                $aChainClassAttributes = & $aSequence -Values $aChainAttributes.ToArray()
                $aChainValue = New-DerElement -Tag 0xa1 -Content (& $aSequence -Values @(
                    (New-DerElement -Tag 0xa0 -Content $aChainRaw)
                ))
                return ,(New-DerElement -Tag 0x30 -Content ([byte[]]((New-DerElement -Tag 0x30 -Content ([byte[]]@())) + $aChainClassAttributes + $aChainValue)))
            } finally {
                if ($oChainRsa) { $oChainRsa.Dispose() }
                $oChainSha1.Dispose()
            }
        }

        $aCertificateObjects = [System.Collections.Generic.List[byte[]]]::new()
        $aCertificateObjects.Add($aCertificateObject)
        $hCertificateThumbprints = @{ $Certificate.Thumbprint = $true }
        foreach ($oChainCertificate in $AdditionalCertificates) {
            if ($null -eq $oChainCertificate) { throw 'AdditionalCertificates cannot contain null values.' }
            if ($hCertificateThumbprints.ContainsKey($oChainCertificate.Thumbprint)) { continue }
            $hCertificateThumbprints[$oChainCertificate.Thumbprint] = $true
            $aCertificateObjects.Add((& $aBuildChainCertificateObject $oChainCertificate))
        }
        $aCertificateObjectContent = [System.Collections.Generic.List[byte]]::new()
        foreach ($aObject in $aCertificateObjects) { $aCertificateObjectContent.AddRange([byte[]]$aObject) }
        $aPrivateKeyIdentifierList = New-DerElement -Tag 0xa0 -Content $oKeyIdBytes.ToArray()
        $aPrivateKeySubclassAttributes = New-DerElement -Tag 0xa0 -Content (& $aSequence -Values @($aPrivateKeyIdentifierList))
        $aPrivateKeyObject = New-DerElement -Tag 0x30 -Content ([byte[]]($aCommonObjectAttributes + $aCommonKeyAttributes + $aPrivateKeySubclassAttributes + $aProtectedKey))
        $aKeyGroup = New-DerElement -Tag 0xa0 -Content (New-DerElement -Tag 0xa0 -Content $aPrivateKeyObject)
        $aCertificateGroup = New-DerElement -Tag 0xa4 -Content (New-DerElement -Tag 0xa0 -Content $aCertificateObjectContent.ToArray())
        $aObjectGroups = New-DerElement -Tag 0x30 -Content ([byte[]]($aKeyGroup + $aCertificateGroup))
        $aPkcs15Content = New-DerElement -Tag 0x30 -Content ([byte[]]((& $aMakeInteger 0) + $aObjectGroups))
        $aPkcs15 = New-Pkcs15ContentInfo -Content $aPkcs15Content

        $aHeader = New-Object byte[] 228
        $aHeader[0] = 1
        $aHeader[4] = 1
        [Array]::Copy([Text.Encoding]::ASCII.GetBytes('NMCSecurityWizardCLI101'), 0, $aHeader, 8, 23)
        $aHeader[208] = 1
        $aHeader[212] = 1
        [Array]::Copy([BitConverter]::GetBytes([uint32]$aPkcs15.Length), 0, $aHeader, 216, 4)
        $aCrc16Xmodem = {
            Param([byte[]]$Bytes)
            [uint16]$iCrc = 0
            foreach ($iByte in $Bytes) {
                $iCrc = $iCrc -bxor ([uint16]$iByte -shl 8)
                for ($iBit = 0; $iBit -lt 8; $iBit++) {
                    if (($iCrc -band 0x8000) -ne 0) { $iCrc = [uint16](($iCrc -shl 1) -bxor 0x1021) }
                    else { $iCrc = [uint16]($iCrc -shl 1) }
                }
            }
            return $iCrc
        }
        $iPayloadCrc = [int](& $aCrc16Xmodem $aPkcs15)
        if ($iPayloadCrc -ge 0x8000) { $iPayloadCrc -= 0x10000 }
        [Array]::Copy([BitConverter]::GetBytes([int32]$iPayloadCrc), 0, $aHeader, 220, 4)
        $iHeaderCrc = [int](& $aCrc16Xmodem ([byte[]]$aHeader[0..223]))
        if ($iHeaderCrc -ge 0x8000) { $iHeaderCrc -= 0x10000 }
        [Array]::Copy([BitConverter]::GetBytes([int32]$iHeaderCrc), 0, $aHeader, 224, 4)
        $aFile = if ($WithoutApcHeader) { [byte[]]$aPkcs15 } else { [byte[]]($aHeader + $aPkcs15) }

        $sDestination = [IO.Path]::GetFullPath($Path)
        if ([IO.File]::Exists($sDestination) -and -not $Force) { throw "Destination already exists: $sDestination. Use -Force to overwrite it." }
        if ($PSCmdlet.ShouldProcess($sDestination, 'Write APC P15 private-key file')) {
            [IO.File]::WriteAllBytes($sDestination, $aFile)
            return [pscustomobject]@{
                Path = $sDestination
                Length = $aFile.Length
                Thumbprint = $Certificate.Thumbprint
                KeySize = $iKeyBits
            }
        }
    } finally {
        foreach ($aBytes in $aSensitive) { [Array]::Clear($aBytes, 0, $aBytes.Length) }
        if ($null -ne $oRsa) { $oRsa.Dispose() }
        if ($null -ne $oPublicRsa) { $oPublicRsa.Dispose() }
        $oRandom.Dispose()
    }
}