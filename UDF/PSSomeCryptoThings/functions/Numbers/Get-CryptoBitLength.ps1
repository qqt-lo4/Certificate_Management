function Get-CryptoBitLength {
    <#
    .SYNOPSIS
        Returns the number of significant bits of a non-negative integer.

    .PARAMETER Value
        The integer.

    .OUTPUTS
        System.Int32

    .EXAMPLE
        Get-CryptoBitLength 255   # 8

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [System.Numerics.BigInteger]$Value
    )
    $aBytes = $Value.ToByteArray()
    $iLength = $aBytes.Length
    while ($iLength -gt 0 -and $aBytes[$iLength - 1] -eq 0) { $iLength-- }
    if ($iLength -eq 0) { return 0 }
    $iTop = [int]$aBytes[$iLength - 1]
    $iBits = 0
    while ($iTop -gt 0) { $iBits++; $iTop = $iTop -shr 1 }
    return (($iLength - 1) * 8 + $iBits)
}
