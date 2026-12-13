function Get-CryptoEvpBytesToKey {
    <#
    .SYNOPSIS
        Derives a key and an IV with OpenSSL EVP_BytesToKey (MD5, one iteration).

    .DESCRIPTION
        The derivation used by the legacy encrypted PEM keys ("Proc-Type: 4,ENCRYPTED" /
        "DEK-Info: AES-128-CBC,<iv>"): the salt is the first 8 bytes of the IV.

    .PARAMETER Password
        Password bytes.

    .PARAMETER Salt
        Salt (8 bytes).

    .PARAMETER Length
        Number of bytes to derive (key length; add the IV length to derive both).

    .OUTPUTS
        System.Byte[]

    .EXAMPLE
        Get-CryptoEvpBytesToKey -Password $aPass -Salt $aIV[0..7] -Length 16

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [AllowEmptyCollection()]
        [byte[]]$Password,
        [Parameter(Mandatory, Position = 1)]
        [byte[]]$Salt,
        [Parameter(Mandatory, Position = 2)]
        [int]$Length
    )
    $oResult = New-Object System.IO.MemoryStream
    $aPrevious = New-Object byte[] 0
    while ($oResult.Length -lt $Length) {
        $aPrevious = Get-CryptoHash -Algorithm MD5 -Data (Join-CryptoBytes $aPrevious $Password $Salt)
        $oResult.Write($aPrevious, 0, $aPrevious.Length)
    }
    return ,(Get-CryptoSubBytes $oResult.ToArray() 0 $Length)
}
