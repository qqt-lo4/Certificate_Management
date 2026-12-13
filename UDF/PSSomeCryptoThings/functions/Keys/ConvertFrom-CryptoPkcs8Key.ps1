function ConvertFrom-CryptoPkcs8Key {
    <#
    .SYNOPSIS
        Reads a PKCS#8 PrivateKeyInfo (DER): RSA, EC or Ed25519 (internal).

    .PARAMETER Der
        DER bytes.

    .OUTPUTS
        PSCustomObject (see Import-CryptoPrivateKey).

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param([byte[]]$Der)
    $aFields = Get-CryptoDerChildren (Read-CryptoDerElement $Der)
    $aAlgorithm = Get-CryptoDerChildren $aFields[1]
    $sOid = Get-CryptoDerValue $aAlgorithm[0] -AsOid
    $aPrivate = Get-CryptoDerValue $aFields[2]
    switch ($sOid) {
        "1.2.840.113549.1.1.1" { return (ConvertFrom-CryptoPkcs1RsaKey $aPrivate) }
        "1.2.840.10045.2.1" {
            $sCurve = ConvertFrom-CryptoCurveOid (Get-CryptoDerValue $aAlgorithm[1] -AsOid)
            return (ConvertFrom-CryptoSec1EcKey $aPrivate $sCurve)
        }
        "1.3.101.112" {
            $aSeed = Get-CryptoDerValue (Read-CryptoDerElement $aPrivate)
            return [pscustomobject]@{
                PSTypeName = "PSSomeCryptoThings.PrivateKey"
                Algorithm = "Ed25519"; Seed = $aSeed; PublicKey = (Get-CryptoEd25519PublicKey $aSeed)
            }
        }
    }
    throw "Unsupported PKCS#8 key algorithm (OID $sOid)."
}
