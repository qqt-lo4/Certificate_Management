function Join-CryptoBytes {
    <#
    .SYNOPSIS
        Concatenates byte arrays.

    .DESCRIPTION
        Every argument is a byte array (or $null, ignored). The arrays are concatenated in order.

    .PARAMETER InputArray
        The byte arrays, as positional arguments.

    .OUTPUTS
        System.Byte[]

    .EXAMPLE
        Join-CryptoBytes $aHeader $aBody $aMac

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(ValueFromRemainingArguments)]
        [object[]]$InputArray
    )
    $oStream = New-Object System.IO.MemoryStream
    foreach ($oPart in $InputArray) {
        if ($null -eq $oPart) { continue }
        $aPart = [byte[]]$oPart
        if ($aPart.Length -gt 0) { $oStream.Write($aPart, 0, $aPart.Length) }
    }
    return ,$oStream.ToArray()
}
