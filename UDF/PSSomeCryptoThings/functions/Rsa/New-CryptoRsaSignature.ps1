function New-CryptoRsaSignature {
    <#
    .SYNOPSIS
        Signs data with RSA PKCS#1 v1.5.

    .DESCRIPTION
        Uses the Chinese remainder theorem when the key has its primes (about 3 times faster).

    .PARAMETER Key
        RSA private key (Import-CryptoPrivateKey): N, D and optionally P, Q, DP, DQ, QInv.

    .PARAMETER HashAlgorithm
        SHA1, SHA256, SHA384 or SHA512.

    .PARAMETER Data
        Data to sign.

    .OUTPUTS
        System.Byte[] (as long as the modulus).

    .EXAMPLE
        New-CryptoRsaSignature -Key $oKey -HashAlgorithm SHA512 -Data $aData

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [object]$Key,
        [Parameter(Mandatory, Position = 1)]
        [ValidateSet("SHA1", "SHA256", "SHA384", "SHA512")]
        [string]$HashAlgorithm,
        [Parameter(Mandatory, Position = 2)]
        [AllowEmptyCollection()]
        [byte[]]$Data
    )
    $iLength = [int][Math]::Ceiling((Get-CryptoBitLength $Key.N) / 8)
    $oM = ConvertTo-CryptoBigInteger (Get-CryptoRsaPkcs1Encoding $HashAlgorithm $Data $iLength)
    if ($Key.P -and $Key.Q -and $Key.DP -and $Key.DQ -and $Key.QInv) {
        $oM1 = [bigint]::ModPow($oM, $Key.DP, $Key.P)
        $oM2 = [bigint]::ModPow($oM, $Key.DQ, $Key.Q)
        $oH = [bigint]::Remainder($Key.QInv * ($oM1 - $oM2), $Key.P)
        if ($oH.Sign -lt 0) { $oH += $Key.P }
        $oS = $oM2 + $oH * $Key.Q
    } else {
        $oS = [bigint]::ModPow($oM, $Key.D, $Key.N)
    }
    return ,(ConvertFrom-CryptoBigInteger $oS $iLength)
}
