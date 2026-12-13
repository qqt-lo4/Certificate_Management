function Get-CryptoEdRecoverX {
    <#
    .SYNOPSIS
        Recovers the x coordinate of an Ed25519 point from y and the sign bit (internal).

    .PARAMETER Y
        The y coordinate.

    .PARAMETER Sign
        Sign (parity) of x.

    .OUTPUTS
        System.Numerics.BigInteger, or $null when y does not match a point.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param([System.Numerics.BigInteger]$Y, [int]$Sign)
    $p = $script:P25519
    if ($Y -ge $p) { return $null }
    $oYY = $Y * $Y
    $oX2 = [bigint]::Remainder(($oYY - 1) * [bigint]::ModPow([bigint]::Remainder($script:EdD * $oYY + 1, $p), $p - 2, $p), $p)
    if ($oX2.Sign -lt 0) { $oX2 += $p }
    if ($oX2.IsZero) { if ($Sign -ne 0) { return $null } else { return [bigint]::Zero } }
    $oX = [bigint]::ModPow($oX2, [bigint]::Divide($p + 3, 8), $p)
    if (-not [bigint]::Remainder($oX * $oX - $oX2, $p).IsZero) { $oX = [bigint]::Remainder($oX * $script:EdSqrtM1, $p) }
    if (-not [bigint]::Remainder($oX * $oX - $oX2, $p).IsZero) { return $null }
    $iParity = if ($oX.IsEven) { 0 } else { 1 }
    if ($iParity -ne $Sign) { $oX = $p - $oX }
    return $oX
}
