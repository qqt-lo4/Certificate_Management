function Get-CryptoRandomBytes {
    <#
    .SYNOPSIS
        Returns cryptographically strong random bytes.

    .PARAMETER Count
        Number of bytes.

    .OUTPUTS
        System.Byte[]

    .EXAMPLE
        $aNonce = Get-CryptoRandomBytes -Count 16

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateRange(0, 1073741824)]
        [int]$Count
    )
    $aBytes = New-Object byte[] $Count
    if ($Count -gt 0) { $script:CryptoRng.GetBytes($aBytes) }
    return ,$aBytes
}
