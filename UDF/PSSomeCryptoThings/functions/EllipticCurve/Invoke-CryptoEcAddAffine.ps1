function Invoke-CryptoEcAddAffine {
    <#
    .SYNOPSIS
        Adds an affine point to a Jacobian point (internal).

    .DESCRIPTION
        Mixed addition "madd-2007-bl". Doubles when both points are equal and returns the point at
        infinity ($null) when they are opposite.

    .PARAMETER Curve
        Curve object (Get-CryptoCurve).

    .PARAMETER Point
        Jacobian point (X, Y, Z) or $null.

    .PARAMETER X
        Affine x of the second point.

    .PARAMETER Y
        Affine y of the second point.

    .OUTPUTS
        System.Object[] (X, Y, Z) or $null.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param($Curve, $Point, $X, $Y)
    if ($null -eq $Point) { return ,@($X, $Y, [bigint]::One) }
    $p = $Curve.P
    $oX1 = $Point[0]; $oY1 = $Point[1]; $oZ1 = $Point[2]
    $oZ1Z1 = [bigint]::Remainder($oZ1 * $oZ1, $p)
    $oU2 = [bigint]::Remainder($X * $oZ1Z1, $p)
    $oS2 = [bigint]::Remainder($Y * [bigint]::Remainder($oZ1 * $oZ1Z1, $p), $p)
    $oH = [bigint]::Remainder($oU2 - $oX1, $p)
    $oR = [bigint]::Remainder(2 * ($oS2 - $oY1), $p)
    if ($oH.IsZero) {
        if ($oR.IsZero) { return (Invoke-CryptoEcDouble $Curve $Point) }
        return $null
    }
    $oHH = [bigint]::Remainder($oH * $oH, $p)
    $oI = 4 * $oHH
    $oJ = [bigint]::Remainder($oH * $oI, $p)
    $oV = [bigint]::Remainder($oX1 * $oI, $p)
    $oX3 = [bigint]::Remainder($oR * $oR - $oJ - 2 * $oV, $p)
    $oY3 = [bigint]::Remainder($oR * ($oV - $oX3) - 2 * [bigint]::Remainder($oY1 * $oJ, $p), $p)
    $oZH = $oZ1 + $oH
    $oZ3 = [bigint]::Remainder($oZH * $oZH - $oZ1Z1 - $oHH, $p)
    if ($oX3.Sign -lt 0) { $oX3 += $p }
    if ($oY3.Sign -lt 0) { $oY3 += $p }
    if ($oZ3.Sign -lt 0) { $oZ3 += $p }
    return ,@($oX3, $oY3, $oZ3)
}
