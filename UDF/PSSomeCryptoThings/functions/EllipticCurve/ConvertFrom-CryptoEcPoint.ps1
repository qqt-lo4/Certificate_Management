function ConvertFrom-CryptoEcPoint {
    <#
    .SYNOPSIS
        Decodes an uncompressed point (0x04 || X || Y) and checks that it is on the curve.

    .DESCRIPTION
        Rejecting points outside the curve protects ECDH against invalid-curve attacks.

    .PARAMETER Curve
        Curve name or object.

    .PARAMETER Bytes
        The encoded point.

    .OUTPUTS
        PSCustomObject (X, Y).

    .EXAMPLE
        ConvertFrom-CryptoEcPoint -Curve nistp256 -Bytes $aServerPublicKey

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [object]$Curve,
        [Parameter(Mandatory, Position = 1)]
        [byte[]]$Bytes
    )
    $oCurve = if ($Curve -is [string]) { Get-CryptoCurve $Curve } else { $Curve }
    $iSize = $oCurve.Size
    if ($Bytes.Length -ne (1 + 2 * $iSize) -or $Bytes[0] -ne 4) {
        throw "Invalid $($oCurve.Name) point: only the uncompressed form (0x04 || X || Y, $(1 + 2 * $iSize) bytes) is supported."
    }
    $oX = ConvertTo-CryptoBigInteger (Get-CryptoSubBytes $Bytes 1 $iSize)
    $oY = ConvertTo-CryptoBigInteger (Get-CryptoSubBytes $Bytes (1 + $iSize) $iSize)
    $p = $oCurve.P
    if ($oX -ge $p -or $oY -ge $p) { throw "Invalid $($oCurve.Name) point: coordinate outside the field." }
    $oLeft = [bigint]::Remainder($oY * $oY, $p)
    $oRight = [bigint]::Remainder($oX * $oX * $oX + $oCurve.A * $oX + $oCurve.B, $p)
    if ($oLeft -ne $oRight) { throw "Invalid $($oCurve.Name) point: not on the curve." }
    return [pscustomobject]@{ X = $oX; Y = $oY }
}
