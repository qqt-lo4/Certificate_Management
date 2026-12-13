function ConvertTo-CryptoBigInteger {
    <#
    .SYNOPSIS
        Converts unsigned bytes to a System.Numerics.BigInteger.

    .DESCRIPTION
        The bytes are read as an unsigned number, big-endian by default (the order used by SSH,
        ASN.1 and the NIST curves), little-endian with -LittleEndian (Curve25519).

    .PARAMETER Bytes
        The number bytes.

    .PARAMETER LittleEndian
        Least significant byte first.

    .OUTPUTS
        System.Numerics.BigInteger

    .EXAMPLE
        ConvertTo-CryptoBigInteger (ConvertFrom-CryptoHex "0100")   # 256

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [AllowEmptyCollection()]
        [byte[]]$Bytes,
        [switch]$LittleEndian
    )
    $iLength = $Bytes.Length
    $aLE = New-Object byte[] ($iLength + 1)
    if ($LittleEndian) {
        [Array]::Copy($Bytes, $aLE, $iLength)
    } else {
        for ($i = 0; $i -lt $iLength; $i++) { $aLE[$i] = $Bytes[$iLength - 1 - $i] }
    }
    return (New-Object System.Numerics.BigInteger (,$aLE))
}
