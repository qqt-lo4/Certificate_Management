function ConvertTo-CryptoEdBytes {
    <#
    .SYNOPSIS
        Encodes an Ed25519 point on 32 bytes (internal).

    .PARAMETER Point
        Point in extended coordinates.

    .OUTPUTS
        System.Byte[]

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param($Point)
    $p = $script:P25519
    $oZInv = [bigint]::ModPow([bigint]::Remainder($Point[2] + $p, $p), $p - 2, $p)
    $oX = [bigint]::Remainder($Point[0] * $oZInv, $p); if ($oX.Sign -lt 0) { $oX += $p }
    $oY = [bigint]::Remainder($Point[1] * $oZInv, $p); if ($oY.Sign -lt 0) { $oY += $p }
    $aBytes = ConvertFrom-CryptoBigInteger $oY 32 -LittleEndian
    if (-not $oX.IsEven) { $aBytes[31] = $aBytes[31] -bor 0x80 }
    return ,$aBytes
}
