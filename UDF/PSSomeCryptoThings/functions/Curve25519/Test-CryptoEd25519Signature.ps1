function Test-CryptoEd25519Signature {
    <#
    .SYNOPSIS
        Verifies an Ed25519 signature (RFC 8032).

    .PARAMETER PublicKey
        32-byte public key.

    .PARAMETER Message
        Signed message.

    .PARAMETER Signature
        64-byte signature.

    .OUTPUTS
        System.Boolean

    .EXAMPLE
        Test-CryptoEd25519Signature -PublicKey $aPub -Message $aData -Signature $aSig

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [byte[]]$PublicKey,
        [Parameter(Mandatory, Position = 1)]
        [AllowEmptyCollection()]
        [byte[]]$Message,
        [Parameter(Mandatory, Position = 2)]
        [byte[]]$Signature
    )
    if ($PublicKey.Length -ne 32 -or $Signature.Length -ne 64) { return $false }
    $oA = ConvertFrom-CryptoEdPoint $PublicKey
    if ($null -eq $oA) { return $false }
    $aR = Get-CryptoSubBytes $Signature 0 32
    $oRPoint = ConvertFrom-CryptoEdPoint $aR
    if ($null -eq $oRPoint) { return $false }
    $oS = ConvertTo-CryptoBigInteger (Get-CryptoSubBytes $Signature 32 32) -LittleEndian
    if ($oS -ge $script:EdL) { return $false }
    $oK = [bigint]::Remainder((ConvertTo-CryptoBigInteger (Get-CryptoHash SHA512 (Join-CryptoBytes $aR $PublicKey $Message)) -LittleEndian), $script:EdL)
    $oLeft = Invoke-CryptoEdMultiply $oS
    $oRight = Invoke-CryptoEdAdd $oRPoint (Invoke-CryptoEdMultiply $oK $oA)
    $p = $script:P25519
    # Projective comparison: X1*Z2 = X2*Z1 and Y1*Z2 = Y2*Z1
    if (-not [bigint]::Remainder($oLeft[0] * $oRight[2] - $oRight[0] * $oLeft[2], $p).IsZero) { return $false }
    if (-not [bigint]::Remainder($oLeft[1] * $oRight[2] - $oRight[1] * $oLeft[2], $p).IsZero) { return $false }
    return $true
}
