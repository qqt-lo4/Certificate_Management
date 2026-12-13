function ConvertTo-CryptoHex {
    <#
    .SYNOPSIS
        Converts bytes to a lower case hexadecimal string.

    .PARAMETER Bytes
        The bytes.

    .PARAMETER Separator
        Text inserted between two bytes (none by default).

    .OUTPUTS
        System.String

    .EXAMPLE
        ConvertTo-CryptoHex $aHash -Separator ":"

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [AllowEmptyCollection()]
        [byte[]]$Bytes,
        [string]$Separator = ""
    )
    $sHex = [BitConverter]::ToString($Bytes).ToLowerInvariant()
    return $sHex.Replace("-", $Separator)
}
