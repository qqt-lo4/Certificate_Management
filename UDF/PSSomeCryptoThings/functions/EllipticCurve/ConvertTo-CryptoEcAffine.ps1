function ConvertTo-CryptoEcAffine {
    <#
    .SYNOPSIS
        Converts a Jacobian point to affine coordinates (internal).

    .PARAMETER Curve
        Curve object.

    .PARAMETER Point
        Jacobian point (X, Y, Z) or $null.

    .OUTPUTS
        PSCustomObject (X, Y) or $null.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param($Curve, $Point)
    if ($null -eq $Point -or $Point[2].IsZero) { return $null }
    $p = $Curve.P
    $oZInv = [bigint]::ModPow($Point[2], $p - 2, $p)
    $oZInv2 = [bigint]::Remainder($oZInv * $oZInv, $p)
    return [pscustomobject]@{
        X = [bigint]::Remainder($Point[0] * $oZInv2, $p)
        Y = [bigint]::Remainder($Point[1] * [bigint]::Remainder($oZInv2 * $oZInv, $p), $p)
    }
}
