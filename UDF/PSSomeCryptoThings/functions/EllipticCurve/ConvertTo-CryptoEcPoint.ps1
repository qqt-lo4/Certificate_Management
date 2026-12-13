function ConvertTo-CryptoEcPoint {
    <#
    .SYNOPSIS
        Encodes a point in uncompressed form (0x04 || X || Y).

    .PARAMETER Curve
        Curve name or object.

    .PARAMETER Point
        Object with X and Y.

    .OUTPUTS
        System.Byte[]

    .EXAMPLE
        ConvertTo-CryptoEcPoint -Curve nistp256 -Point $oPublic

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [object]$Curve,
        [Parameter(Mandatory, Position = 1)]
        [object]$Point
    )
    $oCurve = if ($Curve -is [string]) { Get-CryptoCurve $Curve } else { $Curve }
    return ,(Join-CryptoBytes ([byte[]]@(4)) (ConvertFrom-CryptoBigInteger $Point.X $oCurve.Size) (ConvertFrom-CryptoBigInteger $Point.Y $oCurve.Size))
}
