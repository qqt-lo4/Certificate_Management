function Get-CryptoModularInverse {
    <#
    .SYNOPSIS
        Returns the inverse of a number modulo a prime.

    .DESCRIPTION
        Uses Fermat's little theorem (a^(p-2) mod p): the modulus must be prime, which is the case
        for every use in this module (curve fields and group orders).

    .PARAMETER Value
        The number to invert (not a multiple of the modulus).

    .PARAMETER Modulus
        A prime modulus.

    .OUTPUTS
        System.Numerics.BigInteger

    .EXAMPLE
        Get-CryptoModularInverse -Value 3 -Modulus 7   # 5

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
    $oValue = [bigint]::Remainder($Value, $Modulus)
    if ($oValue.Sign -lt 0) { $oValue += $Modulus }
    if ($oValue.IsZero) { throw "Get-CryptoModularInverse : 0 has no inverse." }
    return [bigint]::ModPow($oValue, $Modulus - 2, $Modulus)
}
