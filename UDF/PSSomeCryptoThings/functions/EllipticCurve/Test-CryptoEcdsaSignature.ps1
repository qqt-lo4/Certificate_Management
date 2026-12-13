function Test-CryptoEcdsaSignature {
    <#
    .SYNOPSIS
        Verifies an ECDSA signature on a NIST curve.

    .DESCRIPTION
        The data is hashed with the hash of the curve (as SSH does) unless -HashAlgorithm says
        otherwise.

    .PARAMETER Curve
        Curve name or object.

    .PARAMETER PublicKey
        Public key, uncompressed point.

    .PARAMETER Data
        Signed data.

    .PARAMETER R
        Signature r.

    .PARAMETER S
        Signature s.

    .PARAMETER HashAlgorithm
        Hash to use instead of the curve hash.

    .OUTPUTS
        System.Boolean

    .EXAMPLE
        Test-CryptoEcdsaSignature -Curve nistp256 -PublicKey $aQ -Data $aData -R $oR -S $oS

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [object]$Curve,
        [Parameter(Mandatory, Position = 1)]
        [byte[]]$PublicKey,
        [Parameter(Mandatory, Position = 2)]
        [AllowEmptyCollection()]
        [byte[]]$Data,
        [Parameter(Mandatory)]
        [System.Numerics.BigInteger]$R,
        [Parameter(Mandatory)]
        [System.Numerics.BigInteger]$S,
        [ValidateSet("SHA1", "SHA256", "SHA384", "SHA512")]
        [string]$HashAlgorithm
    )
    $oCurve = if ($Curve -is [string]) { Get-CryptoCurve $Curve } else { $Curve }
    $oN = $oCurve.N
    if ($R.Sign -le 0 -or $R -ge $oN -or $S.Sign -le 0 -or $S -ge $oN) { return $false }
    $oQ = ConvertFrom-CryptoEcPoint -Curve $oCurve -Bytes $PublicKey
    $sHash = if ($HashAlgorithm) { $HashAlgorithm } else { $oCurve.Hash }
    $oE = Get-CryptoEcdsaHashInteger $oCurve (Get-CryptoHash -Algorithm $sHash -Data $Data)
    $oW = Get-CryptoModularInverse $S $oN
    $oU1 = [bigint]::Remainder($oE * $oW, $oN)
    $oU2 = [bigint]::Remainder($R * $oW, $oN)
    $oP1 = Invoke-CryptoEcMultiply -Curve $oCurve -Scalar $oU1
    $oP2 = Invoke-CryptoEcMultiply -Curve $oCurve -Scalar $oU2 -X $oQ.X -Y $oQ.Y
    $oSum = if ($null -eq $oP1) { $oP2 } elseif ($null -eq $oP2) { $oP1 } else {
        ConvertTo-CryptoEcAffine $oCurve (Invoke-CryptoEcAddAffine $oCurve @($oP1.X, $oP1.Y, [bigint]::One) $oP2.X $oP2.Y)
    }
    if ($null -eq $oSum) { return $false }
    return ([bigint]::Remainder($oSum.X, $oN) -eq $R)
}
