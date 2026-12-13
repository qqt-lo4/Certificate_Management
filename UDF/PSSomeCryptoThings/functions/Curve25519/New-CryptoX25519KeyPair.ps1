function New-CryptoX25519KeyPair {
    <#
    .SYNOPSIS
        Generates an ephemeral X25519 key pair.

    .OUTPUTS
        PSCustomObject: PrivateKey (32 bytes), PublicKey (32 bytes).

    .EXAMPLE
        $oPair = New-CryptoX25519KeyPair

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param()
    $aPrivate = Get-CryptoRandomBytes 32
    return [pscustomobject]@{
        PrivateKey = $aPrivate
        PublicKey  = (Invoke-CryptoX25519 -Scalar $aPrivate)
    }
}
