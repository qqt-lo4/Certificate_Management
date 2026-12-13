function Test-CryptoRsaSignature {
    <#
    .SYNOPSIS
        Verifies an RSA PKCS#1 v1.5 signature.

    .PARAMETER Modulus
        Public modulus n.

    .PARAMETER Exponent
        Public exponent e.

    .PARAMETER HashAlgorithm
        SHA1, SHA256, SHA384 or SHA512.

    .PARAMETER Data
        Signed data.

    .PARAMETER Signature
        The signature.

    .OUTPUTS
        System.Boolean

    .EXAMPLE
        Test-CryptoRsaSignature -Modulus $oN -Exponent $oE -HashAlgorithm SHA256 -Data $aData -Signature $aSig

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory)]
        [System.Numerics.BigInteger]$Modulus,
        [Parameter(Mandatory)]
        [System.Numerics.BigInteger]$Exponent,
        [Parameter(Mandatory)]
        [ValidateSet("SHA1", "SHA256", "SHA384", "SHA512")]
        [string]$HashAlgorithm,
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [byte[]]$Data,
        [Parameter(Mandatory)]
        [byte[]]$Signature
    )
    $iLength = [int][Math]::Ceiling((Get-CryptoBitLength $Modulus) / 8)
    if ($Signature.Length -gt $iLength) { return $false }
    $oS = ConvertTo-CryptoBigInteger $Signature
    if ($oS -ge $Modulus) { return $false }
    $aEncoded = ConvertFrom-CryptoBigInteger ([bigint]::ModPow($oS, $Exponent, $Modulus)) $iLength
    return (Test-CryptoBytesEqual $aEncoded (Get-CryptoRsaPkcs1Encoding $HashAlgorithm $Data $iLength))
}
