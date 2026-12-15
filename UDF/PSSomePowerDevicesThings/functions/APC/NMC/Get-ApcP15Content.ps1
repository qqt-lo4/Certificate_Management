function Get-ApcP15Content {
    <#
    .SYNOPSIS
        Extracts PKCS#15 bytes from a legacy APC P15 container.
    .DESCRIPTION
        Checks the APC header signature and declared payload length. This function
        does not validate header checksums or decrypt the private key.
    .PARAMETER Data
        Bytes of an APC P15 container.
    #>
    [CmdletBinding()]
    [OutputType([byte[]])]
    Param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [byte[]]$Data
    )

    if ($Data.Length -lt 228 -or [BitConverter]::ToUInt32($Data, 0) -ne 1 -or
        [BitConverter]::ToUInt32($Data, 4) -ne 1) {
        throw 'Invalid or truncated APC P15 header.'
    }
    $iSize = [BitConverter]::ToUInt32($Data, 216)
    if ($iSize -ne ($Data.Length - 228)) { throw 'Invalid APC P15 header: content length does not match the file.' }
    $aPayload = New-Object byte[] $iSize
    [Array]::Copy($Data, 228, $aPayload, 0, $iSize)
    return ,$aPayload
}