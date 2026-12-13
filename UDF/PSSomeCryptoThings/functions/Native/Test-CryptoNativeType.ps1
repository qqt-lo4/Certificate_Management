function Test-CryptoNativeType {
    <#
    .SYNOPSIS
        Checks a compiled native helper against known answers.

    .DESCRIPTION
        AesCtr: NIST SP 800-38A F.5.1 (AES-128-CTR) and a counter wrap compared with PowerShell.
        Bcrypt: a vector of the OpenBSD bcrypt_pbkdf regression tests.
        Argon2: RFC 9106 test vectors (Argon2d, Argon2i, Argon2id).

    .PARAMETER Name
        AesCtr, Bcrypt or Argon2.

    .PARAMETER Type
        The compiled type.

    .OUTPUTS
        System.Boolean

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory)]
        [string]$Name,
        [Parameter(Mandatory)]
        [type]$Type
    )
    switch ($Name) {
        "AesCtr" {
            $oAes = [System.Security.Cryptography.Aes]::Create()
            $oAes.Mode = [System.Security.Cryptography.CipherMode]::ECB
            $oAes.Padding = [System.Security.Cryptography.PaddingMode]::None
            $oAes.Key = ConvertFrom-CryptoHex "2b7e151628aed2a6abf7158809cf4f3c"
            $aCounter = ConvertFrom-CryptoHex "f0f1f2f3f4f5f6f7f8f9fafbfcfdfeff"
            $aPlain = ConvertFrom-CryptoHex "6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e51"
            $aResult = $Type::Transform($oAes.CreateEncryptor(), $aCounter, $aPlain, 0, $aPlain.Length)
            $bVector = (ConvertTo-CryptoHex $aResult) -eq "874d6191b620e3261bef6864990db6ce9806f66b7970fdff8617187bb9fffdff"
            $bCounter = (ConvertTo-CryptoHex $aCounter) -eq "f0f1f2f3f4f5f6f7f8f9fafbfcfdff01"
            $oAes.Dispose()
            return ($bVector -and $bCounter)
        }
        "Bcrypt" {
            # OpenBSD regress/lib/libutil/bcrypt_pbkdf: "password" / "salt", 4 rounds, 32 bytes
            $oState = Get-CryptoBlowfishInitialState
            $aKey = $Type::Pbkdf([System.Text.Encoding]::ASCII.GetBytes("password"), [System.Text.Encoding]::ASCII.GetBytes("salt"), 32, 4, $oState.P, $oState.S)
            return ((ConvertTo-CryptoHex $aKey) -eq "5bbf0cc293587f1c3635555c27796598d47e579071bf427e9d8fbe842aba34d9")
        }
        "Argon2" {
            # RFC 9106 section 5: password 32 x 0x01, salt 16 x 0x02, secret 8 x 0x03, ad 12 x 0x04,
            # t = 3, m = 32 KiB, p = 4, tag 32 bytes
            $aPass = [byte[]](,1 * 32); $aSalt = [byte[]](,2 * 16); $aSecret = [byte[]](,3 * 8); $aAd = [byte[]](,4 * 12)
            $hExpected = @{
                0 = "512b391b6f1162975371d30919734294f868e3be3984f3c1a13a4db9fabe4acb"
                1 = "c814d9d1dc7f37aa13f0d77f2494bda1c8de6b016dd388d29952a4c4672b6ce8"
                2 = "0d640df58d78766c08c037a34a8b53c9d01ef0452d75b65eb52520e96b01e659"
            }
            foreach ($iType in 0, 1, 2) {
                $aTag = $Type::Hash($iType, $aPass, $aSalt, $aSecret, $aAd, 3, 32, 4, 32)
                if ((ConvertTo-CryptoHex $aTag) -ne $hExpected[$iType]) { return $false }
            }
            return $true
        }
    }
    return $false
}
