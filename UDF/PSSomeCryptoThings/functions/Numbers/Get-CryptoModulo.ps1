function Get-CryptoModulo {
    <#
    .SYNOPSIS
        Returns the non-negative remainder of a division (a mod m, between 0 and m-1).

    .DESCRIPTION
        [System.Numerics.BigInteger]::Remainder keeps the sign of the dividend; this function always
        returns a value in [0, m-1].

    .PARAMETER Value
        The dividend.

    .PARAMETER Modulus
        The divisor (positive).

    .OUTPUTS
        System.Numerics.BigInteger

    .EXAMPLE
        Get-CryptoModulo -Value -5 -Modulus 7   # 2

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [System.Numerics.BigInteger]$Value,
        [Parameter(Mandatory, Position = 1)]
        [System.Numerics.BigInteger]$Modulus
    )
    $oResult = [bigint]::Remainder($Value, $Modulus)
    if ($oResult.Sign -lt 0) { $oResult += $Modulus }
    return $oResult
}
