function Invoke-CryptoEdMultiply {
    <#
    .SYNOPSIS
        Multiplies an Ed25519 point by a scalar (internal).

    .PARAMETER Scalar
        The multiplier (non-negative).

    .PARAMETER Point
        Point in extended coordinates; the base point B when omitted.

    .OUTPUTS
        System.Object[] (X, Y, Z, T).

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param([System.Numerics.BigInteger]$Scalar, $Point)
    if ($null -eq $Point) { $Point = $script:EdG }
    $oAcc = @([bigint]::Zero, [bigint]::One, [bigint]::One, [bigint]::Zero)
    $aBytes = $Scalar.ToByteArray()
    for ($i = 0; $i -lt $aBytes.Length; $i++) {
        $iByte = [int]$aBytes[$i]
        for ($iBit = 0; $iBit -lt 8; $iBit++) {
            if ((($iByte -shr $iBit) -band 1) -eq 1) { $oAcc = Invoke-CryptoEdAdd $oAcc $Point }
            $Point = Invoke-CryptoEdAdd $Point $Point
        }
    }
    return ,$oAcc
}
