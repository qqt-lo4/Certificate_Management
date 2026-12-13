function New-CryptoHmac {
    <#
    .SYNOPSIS
        Creates a reusable HMAC object (System.Security.Cryptography.HMAC).

    .DESCRIPTION
        The object computes HMACs with ComputeHash(byte[]) and can be reused for many messages
        with the same key (SSH packets). Dispose it when no longer needed.

    .PARAMETER Algorithm
        Hash algorithm.

    .PARAMETER Key
        The HMAC key.

    .OUTPUTS
        System.Security.Cryptography.HMAC

    .EXAMPLE
        $oHmac = New-CryptoHmac -Algorithm SHA256 -Key $aKey; $oHmac.ComputeHash($aData)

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
        [byte[]]$Key
    )
    switch ($Algorithm) {
        "MD5"    { return (New-Object System.Security.Cryptography.HMACMD5 -ArgumentList (,$Key)) }
        "SHA1"   { return (New-Object System.Security.Cryptography.HMACSHA1 -ArgumentList (,$Key)) }
        "SHA256" { return (New-Object System.Security.Cryptography.HMACSHA256 -ArgumentList (,$Key)) }
        "SHA384" { return (New-Object System.Security.Cryptography.HMACSHA384 -ArgumentList (,$Key)) }
        "SHA512" { return (New-Object System.Security.Cryptography.HMACSHA512 -ArgumentList (,$Key)) }
    }
}
