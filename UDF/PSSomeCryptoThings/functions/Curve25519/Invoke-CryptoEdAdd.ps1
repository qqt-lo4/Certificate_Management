function Invoke-CryptoEdAdd {
    <#
    .SYNOPSIS
        Adds two Ed25519 points in extended coordinates (internal).

    .DESCRIPTION
        Unified formulas "add-2008-hwcd-3" (also valid for doubling). Points are arrays (X, Y, Z, T).

    .PARAMETER Point1
        First point.

    .PARAMETER Point2
        Second point.

    .OUTPUTS
        System.Object[] (X, Y, Z, T).

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param($Point1, $Point2)
    $p = $script:P25519
    $oA = [bigint]::Remainder(($Point1[1] - $Point1[0]) * ($Point2[1] - $Point2[0]), $p)
    $oB = [bigint]::Remainder(($Point1[1] + $Point1[0]) * ($Point2[1] + $Point2[0]), $p)
    $oC = [bigint]::Remainder([bigint]::Remainder(2 * $Point1[3] * $Point2[3], $p) * $script:EdD, $p)
    $oD = [bigint]::Remainder(2 * $Point1[2] * $Point2[2], $p)
    $oE = $oB - $oA; $oF = $oD - $oC; $oG = $oD + $oC; $oH = $oB + $oA
    return ,@(
        [bigint]::Remainder($oE * $oF, $p),
        [bigint]::Remainder($oG * $oH, $p),
        [bigint]::Remainder($oF * $oG, $p),
        [bigint]::Remainder($oE * $oH, $p)
    )
}
