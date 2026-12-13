function Invoke-CryptoCbcDecrypt {
    <#
    .SYNOPSIS
        Decrypts a whole message encrypted in CBC mode with PKCS#7 padding.

    .DESCRIPTION
        Used for encrypted private keys (legacy PEM and PKCS#8). The padding is checked: a wrong
        password almost always gives an invalid padding, reported as such.

    .PARAMETER Algorithm
        AES or TripleDES.

    .PARAMETER Key
        The key.

    .PARAMETER InitializationVector
        The initialization vector.

    .PARAMETER Data
        The encrypted message.

    .OUTPUTS
        System.Byte[]

    .EXAMPLE
        Invoke-CryptoCbcDecrypt -Algorithm AES -Key $aKey -InitializationVector $aIV -Data $aEncrypted

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory)]
        [ValidateSet("AES", "TripleDES")]
        [string]$Algorithm,
        [Parameter(Mandatory)]
        [byte[]]$Key,
        [Parameter(Mandatory)]
        [byte[]]$InitializationVector,
        [Parameter(Mandatory)]
        [byte[]]$Data
    )
    $oCipher = New-CryptoCipher -Algorithm $Algorithm -Mode CBC -Key $Key -InitializationVector $InitializationVector -Decrypt
    try {
        $aPlain = Invoke-CryptoCipher -Cipher $oCipher -Data $Data
    } finally {
        $oCipher.Transform.Dispose(); $oCipher.Provider.Dispose()
    }
    $iPad = [int]$aPlain[$aPlain.Length - 1]
    $bValid = ($iPad -ge 1 -and $iPad -le $oCipher.BlockSize -and $iPad -le $aPlain.Length)
    if ($bValid) {
        for ($i = $aPlain.Length - $iPad; $i -lt $aPlain.Length; $i++) { if ($aPlain[$i] -ne $iPad) { $bValid = $false } }
    }
    if (-not $bValid) { throw "Decryption failed (invalid padding): wrong passphrase or damaged data." }
    return ,(Get-CryptoSubBytes $aPlain 0 ($aPlain.Length - $iPad))
}
