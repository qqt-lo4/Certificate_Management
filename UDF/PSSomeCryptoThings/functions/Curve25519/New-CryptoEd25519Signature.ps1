function New-CryptoEd25519Signature {
    <#
    .SYNOPSIS
        Signs a message with Ed25519 (RFC 8032).

    .PARAMETER Seed
        The 32-byte private key (seed).

    .PARAMETER Message
        The message.

    .PARAMETER PublicKey
        The public key, computed from the seed when omitted.

    .OUTPUTS
        System.Byte[] (64-byte signature R || S).

    .EXAMPLE
        New-CryptoEd25519Signature -Seed $aSeed -Message $aData

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [byte[]]$Seed,
        [Parameter(Mandatory, Position = 1)]
        [AllowEmptyCollection()]
        [byte[]]$Message,
        [byte[]]$PublicKey
    )
    if (-not $PublicKey) { $PublicKey = Get-CryptoEd25519PublicKey $Seed }
    $oL = $script:EdL
    $aHash = Get-CryptoHash SHA512 $Seed
    $aScalar = Get-CryptoSubBytes $aHash 0 32
    $aScalar[0] = $aScalar[0] -band 248
    $aScalar[31] = ($aScalar[31] -band 127) -bor 64
    $oA = ConvertTo-CryptoBigInteger $aScalar -LittleEndian
    $aPrefix = Get-CryptoSubBytes $aHash 32 32
    $oR = [bigint]::Remainder((ConvertTo-CryptoBigInteger (Get-CryptoHash SHA512 (Join-CryptoBytes $aPrefix $Message)) -LittleEndian), $oL)
    $aR = ConvertTo-CryptoEdBytes (Invoke-CryptoEdMultiply $oR)
    $oK = [bigint]::Remainder((ConvertTo-CryptoBigInteger (Get-CryptoHash SHA512 (Join-CryptoBytes $aR $PublicKey $Message)) -LittleEndian), $oL)
    $oS = [bigint]::Remainder($oR + $oK * $oA, $oL)
    return ,(Join-CryptoBytes $aR (ConvertFrom-CryptoBigInteger $oS 32 -LittleEndian))
}
