function ConvertFrom-CryptoSec1EcKey {
    <#
    .SYNOPSIS
        Reads a SEC 1 ECPrivateKey (DER) (internal).

    .PARAMETER Der
        DER bytes.

    .PARAMETER Curve
        Curve name when the key does not carry its parameters (inside PKCS#8).

    .OUTPUTS
        PSCustomObject: Algorithm = ECDSA, Curve, D, PublicKey.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param([byte[]]$Der, [string]$Curve)
    $aFields = Get-CryptoDerChildren (Read-CryptoDerElement $Der)
    $oD = ConvertTo-CryptoBigInteger (Get-CryptoDerValue $aFields[1])
    $aPublic = $null
    foreach ($oField in $aFields | Select-Object -Skip 2) {
        if ($oField.Tag -eq 0xA0) { $Curve = ConvertFrom-CryptoCurveOid (Get-CryptoDerValue (Get-CryptoDerChildren $oField)[0] -AsOid) }
        if ($oField.Tag -eq 0xA1) {
            $aBits = Get-CryptoDerValue (Get-CryptoDerChildren $oField)[0]
            $aPublic = Get-CryptoSubBytes $aBits 1 ($aBits.Length - 1)
        }
    }
    if (-not $Curve) { throw "EC private key without curve." }
    $oCurve = Get-CryptoCurve $Curve
    if (-not $aPublic) { $aPublic = ConvertTo-CryptoEcPoint $oCurve (Invoke-CryptoEcMultiply -Curve $oCurve -Scalar $oD) }
    return [pscustomobject]@{
        PSTypeName = "PSSomeCryptoThings.PrivateKey"
        Algorithm = "ECDSA"; Curve = $oCurve.Name; D = $oD; PublicKey = $aPublic
    }
}
