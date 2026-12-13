function Get-CryptoEcdsaHashInteger {
    <#
    .SYNOPSIS
        Converts a hash to the ECDSA integer e (leftmost bits, as many as the group order) (internal).

    .PARAMETER Curve
        Curve object.

    .PARAMETER Hash
        The hash bytes.

    .OUTPUTS
        System.Numerics.BigInteger

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param($Curve, [byte[]]$Hash)
    $oE = ConvertTo-CryptoBigInteger $Hash
    $iOrderBits = Get-CryptoBitLength $Curve.N
    $iHashBits = $Hash.Length * 8
    if ($iHashBits -gt $iOrderBits) { $oE = $oE -shr ($iHashBits - $iOrderBits) }
    return $oE
}
