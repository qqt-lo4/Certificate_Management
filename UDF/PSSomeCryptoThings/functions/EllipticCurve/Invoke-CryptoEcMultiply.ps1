function Invoke-CryptoEcMultiply {
    <#
    .SYNOPSIS
        Multiplies a point of a NIST curve by a scalar.

    .DESCRIPTION
        Double-and-add in Jacobian coordinates, a single modular inversion at the end. Written in
        PowerShell: about 0.25 s on P-256, 1 s on P-521.

    .PARAMETER Curve
        Curve name or object (Get-CryptoCurve).

    .PARAMETER Scalar
        The multiplier.

    .PARAMETER X
        Affine x of the point; the base point G of the curve when X and Y are omitted.

    .PARAMETER Y
        Affine y of the point.

    .OUTPUTS
        PSCustomObject (X, Y), or $null for the point at infinity.

    .EXAMPLE
        $oPublic = Invoke-CryptoEcMultiply -Curve nistp256 -Scalar $oPrivate

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [object]$Curve,
        [Parameter(Mandatory, Position = 1)]
        [System.Numerics.BigInteger]$Scalar,
        [Parameter(Position = 2)]
        [object]$X,
        [Parameter(Position = 3)]
        [object]$Y
    )
    $oCurve = if ($Curve -is [string]) { Get-CryptoCurve $Curve } else { $Curve }
    if ($null -eq $X) { $X = $oCurve.Gx; $Y = $oCurve.Gy }
    $oX = [bigint]$X; $oY = [bigint]$Y
    $oK = [bigint]::Remainder($Scalar, $oCurve.N)
    if ($oK.Sign -lt 0) { $oK += $oCurve.N }
    if ($oK.IsZero) { return $null }
    $aBytes = $oK.ToByteArray()
    $oAcc = $null
    for ($i = $aBytes.Length - 1; $i -ge 0; $i--) {
        $iByte = [int]$aBytes[$i]
        for ($iBit = 7; $iBit -ge 0; $iBit--) {
            if ($null -ne $oAcc) { $oAcc = Invoke-CryptoEcDouble $oCurve $oAcc }
            if ((($iByte -shr $iBit) -band 1) -eq 1) { $oAcc = Invoke-CryptoEcAddAffine $oCurve $oAcc $oX $oY }
        }
    }
    return (ConvertTo-CryptoEcAffine -Curve $oCurve -Point $oAcc)
}
