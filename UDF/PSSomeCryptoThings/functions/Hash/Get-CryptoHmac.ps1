function Get-CryptoHmac {
    <#
    .SYNOPSIS
        Computes the HMAC of a message.

    .PARAMETER Algorithm
        Hash algorithm.

    .PARAMETER Key
        The HMAC key.

    .PARAMETER Data
        The message.

    .OUTPUTS
        System.Byte[]

    .EXAMPLE
        Get-CryptoHmac -Algorithm SHA256 -Key $aKey -Data $aMessage

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateSet("MD5", "SHA1", "SHA256", "SHA384", "SHA512")]
        [string]$Algorithm,
        [Parameter(Mandatory, Position = 1)]
        [AllowEmptyCollection()]
        [byte[]]$Key,
        [Parameter(Mandatory, Position = 2)]
        [AllowEmptyCollection()]
        [byte[]]$Data
    )
    $oHmac = New-CryptoHmac -Algorithm $Algorithm -Key $Key
    try {
        return ,$oHmac.ComputeHash($Data)
    } finally {
        $oHmac.Dispose()
    }
}
