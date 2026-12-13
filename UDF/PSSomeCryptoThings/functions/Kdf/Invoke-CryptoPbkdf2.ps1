function Invoke-CryptoPbkdf2 {
    <#
    .SYNOPSIS
        Derives a key with PBKDF2 (RFC 8018), HMAC-SHA1/256/384/512.

    .DESCRIPTION
        Uses System.Security.Cryptography.Rfc2898DeriveBytes (.NET Framework 4.7.2 or later and
        .NET Core), so no native code is involved. Used for encrypted PKCS#8 private keys.

    .PARAMETER Algorithm
        HMAC hash algorithm.

    .PARAMETER Password
        Password bytes.

    .PARAMETER Salt
        Salt.

    .PARAMETER Iterations
        Number of iterations.

    .PARAMETER Length
        Number of bytes to derive.

    .OUTPUTS
        System.Byte[]

    .EXAMPLE
        Invoke-CryptoPbkdf2 -Algorithm SHA256 -Password $aPass -Salt $aSalt -Iterations 2048 -Length 32

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateSet("SHA1", "SHA256", "SHA384", "SHA512")]
        [string]$Algorithm,
        [Parameter(Mandatory, Position = 1)]
        [AllowEmptyCollection()]
        [byte[]]$Password,
        [Parameter(Mandatory, Position = 2)]
        [byte[]]$Salt,
        [Parameter(Mandatory, Position = 3)]
        [ValidateRange(1, 100000000)]
        [int]$Iterations,
        [Parameter(Mandatory, Position = 4)]
        [ValidateRange(1, 1048576)]
        [int]$Length
    )
    # .NET Framework refuses salts shorter than 8 bytes: PowerShell loop in that case
    if ($Salt.Length -ge 8) {
        $oHashName = New-Object System.Security.Cryptography.HashAlgorithmName $Algorithm
        $oKdf = New-Object System.Security.Cryptography.Rfc2898DeriveBytes -ArgumentList $Password, $Salt, $Iterations, $oHashName
        try {
            return ,$oKdf.GetBytes($Length)
        } finally {
            $oKdf.Dispose()
        }
    }
    $oHmac = New-CryptoHmac -Algorithm $Algorithm -Key $Password
    try {
        $oResult = New-Object System.IO.MemoryStream
        for ($iBlock = 1; $oResult.Length -lt $Length; $iBlock++) {
            $aU = $oHmac.ComputeHash((Join-CryptoBytes $Salt ([byte[]]@((($iBlock -shr 24) -band 255), (($iBlock -shr 16) -band 255), (($iBlock -shr 8) -band 255), ($iBlock -band 255)))))
            $aT = $aU
            for ($i = 1; $i -lt $Iterations; $i++) {
                $aU = $oHmac.ComputeHash($aU)
                $aT = Invoke-CryptoXor $aT $aU
            }
            $oResult.Write($aT, 0, $aT.Length)
        }
        return ,(Get-CryptoSubBytes $oResult.ToArray() 0 $Length)
    } finally {
        $oHmac.Dispose()
    }
}
