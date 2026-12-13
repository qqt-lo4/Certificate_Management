function ConvertFrom-CryptoEdPoint {
    <#
    .SYNOPSIS
        Decodes a 32-byte Ed25519 point (internal).

    .PARAMETER Bytes
        The encoded point.

    .OUTPUTS
        System.Object[] (X, Y, Z, T), or $null when the bytes do not encode a point.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param([byte[]]$Bytes)
    if ($Bytes.Length -ne 32) { return $null }
    $aCopy = [byte[]]$Bytes.Clone()
    $iSign = ([int]$aCopy[31] -shr 7) -band 1
    $aCopy[31] = $aCopy[31] -band 0x7F
    $oY = ConvertTo-CryptoBigInteger $aCopy -LittleEndian
    $oX = Get-CryptoEdRecoverX -Y $oY -Sign $iSign
    if ($null -eq $oX) { return $null }
    return ,@($oX, $oY, [bigint]::One, [bigint]::Remainder($oX * $oY, $script:P25519))
}
