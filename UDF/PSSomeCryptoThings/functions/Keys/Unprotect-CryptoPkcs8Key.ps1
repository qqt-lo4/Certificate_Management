function Unprotect-CryptoPkcs8Key {
    <#
    .SYNOPSIS
        Decrypts a PKCS#8 EncryptedPrivateKeyInfo protected with PBES2 (PBKDF2 + AES/3DES-CBC) (internal).

    .PARAMETER Der
        DER bytes of the encrypted key.

    .PARAMETER Password
        Passphrase bytes.

    .OUTPUTS
        System.Byte[] (DER of the PrivateKeyInfo).

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param([byte[]]$Der, [byte[]]$Password)
    $aFields = Get-CryptoDerChildren (Read-CryptoDerElement $Der)
    $aAlgorithm = Get-CryptoDerChildren $aFields[0]
    $sScheme = Get-CryptoDerValue $aAlgorithm[0] -AsOid
    if ($sScheme -ne "1.2.840.113549.1.5.13") { throw "Unsupported PKCS#8 encryption (OID $sScheme): only PBES2 is supported." }
    $aParams = Get-CryptoDerChildren $aAlgorithm[1]
    $aKdf = Get-CryptoDerChildren $aParams[0]
    $aEncryption = Get-CryptoDerChildren $aParams[1]
    if ((Get-CryptoDerValue $aKdf[0] -AsOid) -ne "1.2.840.113549.1.5.12") { throw "Unsupported PKCS#8 key derivation: only PBKDF2 is supported." }
    $aKdfParams = Get-CryptoDerChildren $aKdf[1]
    $aSalt = Get-CryptoDerValue $aKdfParams[0]
    $iIterations = [int](Get-CryptoDerValue $aKdfParams[1] -AsInteger)
    $sPrf = "SHA1"
    foreach ($oParam in $aKdfParams | Select-Object -Skip 2) {
        if ($oParam.Tag -eq 0x30) {
            $sPrfOid = Get-CryptoDerValue (Get-CryptoDerChildren $oParam)[0] -AsOid
            $sPrf = switch ($sPrfOid) {
                "1.2.840.113549.2.7"  { "SHA1" }
                "1.2.840.113549.2.9"  { "SHA256" }
                "1.2.840.113549.2.10" { "SHA384" }
                "1.2.840.113549.2.11" { "SHA512" }
                default { throw "Unsupported PBKDF2 hash (OID $sPrfOid)." }
            }
        }
    }
    $sCipherOid = Get-CryptoDerValue $aEncryption[0] -AsOid
    $aIV = Get-CryptoDerValue $aEncryption[1]
    $sAlgorithm, $iKeyLength = switch ($sCipherOid) {
        "2.16.840.1.101.3.4.1.2"  { "AES", 16 }
        "2.16.840.1.101.3.4.1.22" { "AES", 24 }
        "2.16.840.1.101.3.4.1.42" { "AES", 32 }
        "1.2.840.113549.3.7"      { "TripleDES", 24 }
        default { throw "Unsupported PKCS#8 cipher (OID $sCipherOid)." }
    }
    $aKey = Invoke-CryptoPbkdf2 -Algorithm $sPrf -Password $Password -Salt $aSalt -Iterations $iIterations -Length $iKeyLength
    return ,(Invoke-CryptoCbcDecrypt -Algorithm $sAlgorithm -Key $aKey -InitializationVector $aIV -Data (Get-CryptoDerValue $aFields[1]))
}
