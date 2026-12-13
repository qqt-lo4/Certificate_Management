function Read-CryptoDerElement {
    <#
    .SYNOPSIS
        Reads one DER (ASN.1) element at a given position.

    .PARAMETER Bytes
        The DER data.

    .PARAMETER Offset
        Position of the element.

    .OUTPUTS
        PSCustomObject: Tag, Constructed, ValueOffset, Length, End, Bytes (reference to the data).

    .EXAMPLE
        $oSequence = Read-CryptoDerElement -Bytes $aDer

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [byte[]]$Bytes,
        [Parameter(Position = 1)]
        [int]$Offset = 0
    )
    if ($Offset + 2 -gt $Bytes.Length) { throw "Invalid DER data: truncated element at $Offset." }
    $iTag = [int]$Bytes[$Offset]
    $iPos = $Offset + 1
    $iLength = [int]$Bytes[$iPos]; $iPos++
    if ($iLength -ge 0x80) {
        $iCount = $iLength -band 0x7F
        if ($iCount -lt 1 -or $iCount -gt 4) { throw "Invalid DER data: unsupported length encoding at $Offset." }
        $iLength = 0
        for ($i = 0; $i -lt $iCount; $i++) { $iLength = ($iLength -shl 8) -bor [int]$Bytes[$iPos]; $iPos++ }
    }
    if ($iPos + $iLength -gt $Bytes.Length) { throw "Invalid DER data: element at $Offset overruns the data." }
    return [pscustomobject]@{
        Tag         = $iTag
        Constructed = (($iTag -band 0x20) -ne 0)
        ValueOffset = $iPos
        Length      = $iLength
        End         = $iPos + $iLength
        Bytes       = $Bytes
    }
}
