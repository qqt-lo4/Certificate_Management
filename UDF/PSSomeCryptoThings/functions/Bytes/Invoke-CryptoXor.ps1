function Invoke-CryptoXor {
    <#
    .SYNOPSIS
        XORs two byte arrays of the same length.

    .DESCRIPTION
        The operation is done on whole numbers (System.Numerics.BigInteger) rather than byte by byte,
        which keeps it fast in PowerShell even for large arrays.

    .PARAMETER ReferenceBytes
        First array.

    .PARAMETER DifferenceBytes
        Second array, same length.

    .OUTPUTS
        System.Byte[]

    .EXAMPLE
        Invoke-CryptoXor $aData $aKeyStream

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [AllowEmptyCollection()]
        [byte[]]$ReferenceBytes,
        [Parameter(Mandatory, Position = 1)]
        [AllowEmptyCollection()]
        [byte[]]$DifferenceBytes
    )
    $iLength = $ReferenceBytes.Length
    if ($DifferenceBytes.Length -ne $iLength) { throw "Invoke-CryptoXor : arrays of different lengths ($iLength / $($DifferenceBytes.Length))." }
    if ($iLength -eq 0) { return ,(New-Object byte[] 0) }
    # An extra zero byte keeps both numbers positive
    $aA = New-Object byte[] ($iLength + 1); [Array]::Copy($ReferenceBytes, $aA, $iLength)
    $aB = New-Object byte[] ($iLength + 1); [Array]::Copy($DifferenceBytes, $aB, $iLength)
    $aXor = [System.Numerics.BigInteger]::op_ExclusiveOr((New-Object System.Numerics.BigInteger (,$aA)), (New-Object System.Numerics.BigInteger (,$aB))).ToByteArray()
    $aResult = New-Object byte[] $iLength
    [Array]::Copy($aXor, $aResult, [Math]::Min($iLength, $aXor.Length))
    return ,$aResult
}
