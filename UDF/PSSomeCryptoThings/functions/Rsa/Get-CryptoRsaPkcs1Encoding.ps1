function Get-CryptoRsaPkcs1Encoding {
    <#
    .SYNOPSIS
        Builds the EMSA-PKCS1-v1_5 encoding of a message (RFC 8017 section 9.2) (internal).

    .PARAMETER HashAlgorithm
        SHA1, SHA256 or SHA512 (and SHA384).

    .PARAMETER Data
        The message (hashed here).

    .PARAMETER Length
        Length of the modulus in bytes.

    .OUTPUTS
        System.Byte[]

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param([string]$HashAlgorithm, [byte[]]$Data, [int]$Length)
    $hDigestInfo = @{
        SHA1   = "3021300906052b0e03021a05000414"
        SHA256 = "3031300d060960864801650304020105000420"
        SHA384 = "3041300d060960864801650304020205000430"
        SHA512 = "3051300d060960864801650304020305000440"
    }
    $aT = Join-CryptoBytes (ConvertFrom-CryptoHex $hDigestInfo[$HashAlgorithm]) (Get-CryptoHash $HashAlgorithm $Data)
    if ($Length -lt $aT.Length + 11) { throw "RSA key too short for a $HashAlgorithm signature." }
    $aEncoded = New-Object byte[] $Length
    $aEncoded[1] = 1
    for ($i = 2; $i -lt ($Length - $aT.Length - 1); $i++) { $aEncoded[$i] = 0xFF }
    [Array]::Copy($aT, 0, $aEncoded, $Length - $aT.Length, $aT.Length)
    return ,$aEncoded
}
