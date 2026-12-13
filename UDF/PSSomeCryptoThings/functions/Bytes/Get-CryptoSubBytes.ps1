function Get-CryptoSubBytes {
    <#
    .SYNOPSIS
        Returns a copy of a part of a byte array.

    .PARAMETER Bytes
        Source array.

    .PARAMETER Offset
        Index of the first byte.

    .PARAMETER Count
        Number of bytes; by default up to the end of the array.

    .OUTPUTS
        System.Byte[]

    .EXAMPLE
        Get-CryptoSubBytes -Bytes $aData -Offset 4 -Count 16

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [AllowEmptyCollection()]
        [byte[]]$Bytes,
        [Parameter(Position = 1)]
        [int]$Offset = 0,
        [Parameter(Position = 2)]
        [int]$Count = -1
    )
    if ($Count -lt 0) { $Count = $Bytes.Length - $Offset }
    if ($Offset -lt 0 -or $Count -lt 0 -or ($Offset + $Count) -gt $Bytes.Length) {
        throw "Get-CryptoSubBytes : range $Offset+$Count is outside an array of $($Bytes.Length) bytes."
    }
    $aResult = New-Object byte[] $Count
    if ($Count -gt 0) { [Array]::Copy($Bytes, $Offset, $aResult, 0, $Count) }
    return ,$aResult
}
