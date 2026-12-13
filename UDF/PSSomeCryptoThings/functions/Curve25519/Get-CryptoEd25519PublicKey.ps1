function Get-CryptoEd25519PublicKey {
    <#
    .SYNOPSIS
        Computes the Ed25519 public key of a 32-byte seed (RFC 8032).

    .PARAMETER Seed
        The 32-byte private key (seed).

    .OUTPUTS
        System.Byte[] (32 bytes).

    .EXAMPLE
        Get-CryptoEd25519PublicKey -Seed $aSeed

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [byte[]]$Seed
    )
    if ($Seed.Length -ne 32) { throw "Get-CryptoEd25519PublicKey : the seed must be 32 bytes." }
    $aHash = Get-CryptoHash SHA512 $Seed
    $aScalar = Get-CryptoSubBytes $aHash 0 32
    $aScalar[0] = $aScalar[0] -band 248
    $aScalar[31] = ($aScalar[31] -band 127) -bor 64
    return ,(ConvertTo-CryptoEdBytes (Invoke-CryptoEdMultiply (ConvertTo-CryptoBigInteger $aScalar -LittleEndian)))
}
