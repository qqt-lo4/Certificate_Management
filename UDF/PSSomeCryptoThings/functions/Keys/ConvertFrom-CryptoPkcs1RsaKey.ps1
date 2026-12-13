function ConvertFrom-CryptoPkcs1RsaKey {
    <#
    .SYNOPSIS
        Reads a PKCS#1 RSAPrivateKey (DER) (internal).

    .PARAMETER Der
        DER bytes.

    .OUTPUTS
        PSCustomObject: Algorithm = RSA, N, E, D, P, Q, DP, DQ, QInv.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param([byte[]]$Der)
    $aFields = Get-CryptoDerChildren (Read-CryptoDerElement $Der)
    if ($aFields.Count -lt 9) { throw "Invalid PKCS#1 RSA private key." }
    $aValues = foreach ($oField in $aFields[1..8]) { Get-CryptoDerValue $oField -AsInteger }
    return [pscustomobject]@{
        PSTypeName = "PSSomeCryptoThings.PrivateKey"
        Algorithm = "RSA"
        N = $aValues[0]; E = $aValues[1]; D = $aValues[2]; P = $aValues[3]; Q = $aValues[4]
        DP = $aValues[5]; DQ = $aValues[6]; QInv = $aValues[7]
    }
}
