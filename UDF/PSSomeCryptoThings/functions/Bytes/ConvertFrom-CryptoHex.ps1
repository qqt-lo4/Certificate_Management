function ConvertFrom-CryptoHex {
    <#
    .SYNOPSIS
        Converts a hexadecimal string to bytes.

    .DESCRIPTION
        Spaces, colons and line breaks are ignored ("01 ab:CD" is accepted).

    .PARAMETER Hex
        The hexadecimal string.

    .OUTPUTS
        System.Byte[]

    .EXAMPLE
        ConvertFrom-CryptoHex "00112233"

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [AllowEmptyString()]
        [string]$Hex
    )
    $sHex = $Hex -replace '[\s:]', ''
    if (($sHex.Length % 2) -ne 0 -or $sHex -notmatch '^[0-9A-Fa-f]*$') { throw "ConvertFrom-CryptoHex : '$Hex' is not a valid hexadecimal string." }
    $aBytes = New-Object byte[] ($sHex.Length / 2)
    for ($i = 0; $i -lt $aBytes.Length; $i++) { $aBytes[$i] = [Convert]::ToByte($sHex.Substring($i * 2, 2), 16) }
    return ,$aBytes
}
