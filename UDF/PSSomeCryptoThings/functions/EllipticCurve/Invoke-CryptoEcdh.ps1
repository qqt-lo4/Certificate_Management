function Invoke-CryptoEcdh {
    <#
    .SYNOPSIS
        Computes an ECDH shared secret on a NIST curve.

    .DESCRIPTION
        Returns the x coordinate of PrivateKey * PeerPublicKey, the raw shared secret that SSH
        ("ecdh-sha2-nistp*") and most protocols feed to their own key derivation. The peer point is
        checked to be on the curve.

    .PARAMETER Curve
        Curve name or object.

    .PARAMETER PrivateKey
        Own private scalar.

    .PARAMETER PeerPublicKey
        Peer public key, uncompressed point.

    .OUTPUTS
        System.Numerics.BigInteger (x coordinate of the shared point).

    .EXAMPLE
        $oSecret = Invoke-CryptoEcdh -Curve nistp256 -PrivateKey $oPair.PrivateKey -PeerPublicKey $aServerPoint

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [object]$Curve,
        [Parameter(Mandatory, Position = 1)]
        [System.Numerics.BigInteger]$PrivateKey,
        [Parameter(Mandatory, Position = 2)]
        [byte[]]$PeerPublicKey
    )
    $oCurve = if ($Curve -is [string]) { Get-CryptoCurve $Curve } else { $Curve }
    $oPeer = ConvertFrom-CryptoEcPoint -Curve $oCurve -Bytes $PeerPublicKey
    $oShared = Invoke-CryptoEcMultiply -Curve $oCurve -Scalar $PrivateKey -X $oPeer.X -Y $oPeer.Y
    if ($null -eq $oShared) { throw "ECDH produced the point at infinity." }
    return $oShared.X
}
