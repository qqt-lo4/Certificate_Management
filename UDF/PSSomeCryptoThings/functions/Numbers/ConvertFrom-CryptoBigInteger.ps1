function ConvertFrom-CryptoBigInteger {
    <#
    .SYNOPSIS
        Converts a non-negative System.Numerics.BigInteger to unsigned bytes of fixed length.

    .DESCRIPTION
        Big-endian by default, little-endian with -LittleEndian. The number is left-padded with
        zeros up to Length bytes; an error is raised when it does not fit. Without Length, the
        shortest encoding is returned (at least one byte).

    .PARAMETER Value
        The number (0 or more).

    .PARAMETER Length
        Number of output bytes.

    .PARAMETER LittleEndian
        Least significant byte first.

    .OUTPUTS
        System.Byte[]

    .EXAMPLE
        ConvertFrom-CryptoBigInteger -Value $oX -Length 32

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [System.Numerics.BigInteger]$Value,
        [Parameter(Position = 1)]
        [int]$Length = 0,
        [switch]$LittleEndian
    )
    if ($Value.Sign -lt 0) { throw "ConvertFrom-CryptoBigInteger : negative numbers are not supported." }
    $aLE = $Value.ToByteArray()
    $iUsed = $aLE.Length
    while ($iUsed -gt 1 -and $aLE[$iUsed - 1] -eq 0) { $iUsed-- }
    if ($Length -le 0) { $Length = $iUsed }
    if ($iUsed -gt $Length -and -not ($iUsed -eq 1 -and $aLE[0] -eq 0)) {
        throw "ConvertFrom-CryptoBigInteger : the number needs $iUsed bytes, more than $Length."
    }
    $aResult = New-Object byte[] $Length
    $iCopy = [Math]::Min($iUsed, $Length)
    if ($LittleEndian) {
        [Array]::Copy($aLE, $aResult, $iCopy)
    } else {
        for ($i = 0; $i -lt $iCopy; $i++) { $aResult[$Length - 1 - $i] = $aLE[$i] }
    }
    return ,$aResult
}
