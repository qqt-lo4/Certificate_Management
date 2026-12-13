function New-CryptoEcKeyPair {
    <#
    .SYNOPSIS
        Generates an ephemeral key pair on a NIST curve (ECDH, ECDSA).

    .PARAMETER Curve
        Curve name or object.

    .OUTPUTS
        PSCustomObject: Curve, PrivateKey (BigInteger), PublicKey (uncompressed point bytes).

    .EXAMPLE
        $oPair = New-CryptoEcKeyPair -Curve nistp256

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [object]$Curve
    )
    $oCurve = if ($Curve -is [string]) { Get-CryptoCurve $Curve } else { $Curve }
    $oPrivate = Get-CryptoRandomScalar $oCurve.N
    $oPublic = Invoke-CryptoEcMultiply -Curve $oCurve -Scalar $oPrivate
    return [pscustomobject]@{
        Curve      = $oCurve.Name
        PrivateKey = $oPrivate
        PublicKey  = (ConvertTo-CryptoEcPoint -Curve $oCurve -Point $oPublic)
    }
}
