function Invoke-CryptoCtrTransform {
    <#
    .SYNOPSIS
        CTR mode in PowerShell (fallback when the native helper is not available).

    .DESCRIPTION
        Builds the counter blocks, encrypts them in one call with the ECB transform, then XORs the
        key stream with the data. The counter of the cipher is incremented (big-endian), one step
        per block, including the last partial block.

    .PARAMETER Cipher
        A CTR cipher made by New-CryptoCipher.

    .PARAMETER Data
        Data to transform.

    .OUTPUTS
        System.Byte[]

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [object]$Cipher,
        [Parameter(Mandatory, Position = 1)]
        [byte[]]$Data
    )
    $iLength = $Data.Length
    $iBlock = $Cipher.BlockSize
    $iBlocks = [int][Math]::Ceiling($iLength / $iBlock)
    $aCounter = $Cipher.Counter
    $aCounters = New-Object byte[] ($iBlocks * $iBlock)
    for ($i = 0; $i -lt $iBlocks; $i++) {
        [Array]::Copy($aCounter, 0, $aCounters, $i * $iBlock, $iBlock)
        for ($j = $iBlock - 1; $j -ge 0; $j--) {
            if ($aCounter[$j] -eq 255) { $aCounter[$j] = 0 } else { $aCounter[$j] = $aCounter[$j] + 1; break }
        }
    }
    $aStream = New-Object byte[] $aCounters.Length
    $null = $Cipher.Transform.TransformBlock($aCounters, 0, $aCounters.Length, $aStream, 0)
    if ($aStream.Length -ne $iLength) { $aStream = Get-CryptoSubBytes $aStream 0 $iLength }
    return ,(Invoke-CryptoXor $Data $aStream)
}
