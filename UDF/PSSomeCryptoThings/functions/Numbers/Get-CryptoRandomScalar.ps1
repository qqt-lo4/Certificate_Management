function Get-CryptoRandomScalar {
    <#
    .SYNOPSIS
        Returns a uniformly distributed random number between 1 and Maximum-1.

    .DESCRIPTION
        64 extra random bits are drawn before the reduction, which makes the bias negligible.

    .PARAMETER Maximum
        Upper bound (excluded), e.g. the order of a curve group.

    .OUTPUTS
        System.Numerics.BigInteger

    .EXAMPLE
        Get-CryptoRandomScalar -Maximum (Get-CryptoCurve nistp256).N

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [System.Numerics.BigInteger]$Maximum
    )
    $aRandom = Get-CryptoRandomBytes ($Maximum.ToByteArray().Length + 8)
    $oValue = ConvertTo-CryptoBigInteger $aRandom
    return ([bigint]::Remainder($oValue, $Maximum - 1) + 1)
}
