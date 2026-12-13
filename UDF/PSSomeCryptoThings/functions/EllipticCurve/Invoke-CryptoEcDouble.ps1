function Invoke-CryptoEcDouble {
    <#
    .SYNOPSIS
        Doubles a point in Jacobian coordinates on a curve with a = -3 (internal).

    .DESCRIPTION
        Formulas "dbl-2001-b" (no modular inversion). The point is an array (X, Y, Z); $null is the
        point at infinity.

    .PARAMETER Curve
        Curve object (Get-CryptoCurve).

    .PARAMETER Point
        Jacobian point or $null.

    .OUTPUTS
        System.Object[] (X, Y, Z) or $null.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param($Curve, $Point)
    if ($null -eq $Point) { return $null }
    $p = $Curve.P
    $oX = $Point[0]; $oY = $Point[1]; $oZ = $Point[2]
    if ($oY.IsZero) { return $null }
    $oDelta = [bigint]::Remainder($oZ * $oZ, $p)
    $oGamma = [bigint]::Remainder($oY * $oY, $p)
    $oBeta = [bigint]::Remainder($oX * $oGamma, $p)
    $oAlpha = [bigint]::Remainder(3 * [bigint]::Remainder(($oX - $oDelta) * ($oX + $oDelta), $p), $p)
    $oX3 = [bigint]::Remainder($oAlpha * $oAlpha - 8 * $oBeta, $p)
    $oYZ = $oY + $oZ
    $oZ3 = [bigint]::Remainder($oYZ * $oYZ - $oGamma - $oDelta, $p)
    $oY3 = [bigint]::Remainder($oAlpha * (4 * $oBeta - $oX3) - 8 * [bigint]::Remainder($oGamma * $oGamma, $p), $p)
    if ($oX3.Sign -lt 0) { $oX3 += $p }
    if ($oY3.Sign -lt 0) { $oY3 += $p }
    if ($oZ3.Sign -lt 0) { $oZ3 += $p }
    return ,@($oX3, $oY3, $oZ3)
}
