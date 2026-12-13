function Get-CryptoHash {
    <#
    .SYNOPSIS
        Computes a hash (MD5, SHA1, SHA256, SHA384, SHA512).

    .PARAMETER Algorithm
        Hash algorithm.

    .PARAMETER Data
        Data to hash.

    .OUTPUTS
        System.Byte[]

    .EXAMPLE
        Get-CryptoHash -Algorithm SHA256 -Data ([Text.Encoding]::UTF8.GetBytes("abc"))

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
        [byte[]]$Data
    )
    $oHash = switch ($Algorithm) {
        "MD5"    { [System.Security.Cryptography.MD5]::Create() }
        "SHA1"   { [System.Security.Cryptography.SHA1]::Create() }
        "SHA256" { [System.Security.Cryptography.SHA256]::Create() }
        "SHA384" { [System.Security.Cryptography.SHA384]::Create() }
        "SHA512" { [System.Security.Cryptography.SHA512]::Create() }
    }
    try {
        return ,$oHash.ComputeHash($Data)
    } finally {
        $oHash.Dispose()
    }
}
