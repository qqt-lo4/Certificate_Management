function Invoke-CryptoCipher {
    <#
    .SYNOPSIS
        Encrypts or decrypts data with a cipher made by New-CryptoCipher.

    .DESCRIPTION
        The cipher state (CTR counter, CBC chaining) moves forward, so consecutive calls process a
        continuous stream. Without padding: the data length must be a multiple of the block size
        (except for the last call in CTR mode).

    .PARAMETER Cipher
        The cipher (New-CryptoCipher).

    .PARAMETER Data
        Data to transform.

    .OUTPUTS
        System.Byte[]

    .EXAMPLE
        Invoke-CryptoCipher -Cipher $oCipher -Data $aBlock

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [object]$Cipher,
        [Parameter(Mandatory, Position = 1)]
        [AllowEmptyCollection()]
        [byte[]]$Data
    )
    $iLength = $Data.Length
    if ($iLength -eq 0) { return ,(New-Object byte[] 0) }
    if ($Cipher.Mode -eq "CTR") {
        $oNative = Get-CryptoNativeType -Name "AesCtr"
        if ($null -ne $oNative) {
            return ,$oNative::Transform($Cipher.Transform, $Cipher.Counter, $Data, 0, $iLength)
        }
        return ,(Invoke-CryptoCtrTransform -Cipher $Cipher -Data $Data)
    }
    if (($iLength % $Cipher.BlockSize) -ne 0) {
        throw "Invoke-CryptoCipher : $iLength bytes is not a multiple of the $($Cipher.BlockSize)-byte block ($($Cipher.Mode) mode, no padding)."
    }
    $aResult = New-Object byte[] $iLength
    $null = $Cipher.Transform.TransformBlock($Data, 0, $iLength, $aResult, 0)
    return ,$aResult
}
