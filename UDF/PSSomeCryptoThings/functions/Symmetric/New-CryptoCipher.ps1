function New-CryptoCipher {
    <#
    .SYNOPSIS
        Creates a stateful block cipher (AES or TripleDES, mode CTR, CBC or ECB).

    .DESCRIPTION
        The returned object keeps its state between calls to Invoke-CryptoCipher: the counter in CTR
        mode, the chaining value in CBC mode. This is what a stream of SSH packets needs.

        CTR is built on the ECB encryptor of .NET; the key stream is produced by the native (C#)
        helper when available (see Get-CryptoNativeAcceleration), otherwise in PowerShell.
        No padding is applied: data must be a multiple of the block size (16 bytes for AES, 8 for
        TripleDES), except for the last call in CTR mode.

    .PARAMETER Algorithm
        AES or TripleDES.

    .PARAMETER Mode
        CTR, CBC or ECB.

    .PARAMETER Key
        The key (16, 24 or 32 bytes for AES; 24 for TripleDES).

    .PARAMETER InitializationVector
        Initial counter (CTR) or initialization vector (CBC); not used in ECB mode.

    .PARAMETER Decrypt
        Decrypt (CBC and ECB). CTR is symmetric and ignores it.

    .OUTPUTS
        PSCustomObject: Algorithm, Mode, BlockSize, Transform, Counter.

    .EXAMPLE
        $oCipher = New-CryptoCipher -Algorithm AES -Mode CTR -Key $aKey -InitializationVector $aIV
        $aEncrypted = Invoke-CryptoCipher -Cipher $oCipher -Data $aPacket

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory)]
        [ValidateSet("AES", "TripleDES")]
        [string]$Algorithm,
        [Parameter(Mandatory)]
        [ValidateSet("CTR", "CBC", "ECB")]
        [string]$Mode,
        [Parameter(Mandatory)]
        [byte[]]$Key,
        [byte[]]$InitializationVector,
        [switch]$Decrypt
    )
    $oAlgorithm = if ($Algorithm -eq "AES") { [System.Security.Cryptography.Aes]::Create() } else { [System.Security.Cryptography.TripleDES]::Create() }
    $oAlgorithm.Padding = [System.Security.Cryptography.PaddingMode]::None
    $oAlgorithm.Key = $Key
    $iBlockSize = [int]($oAlgorithm.BlockSize / 8)
    if ($Mode -ne "ECB" -and ($null -eq $InitializationVector -or $InitializationVector.Length -ne $iBlockSize)) {
        throw "New-CryptoCipher : the IV must be $iBlockSize bytes for $Algorithm-$Mode."
    }
    $oTransform = $null
    $aCounter = $null
    switch ($Mode) {
        "CTR" {
            $oAlgorithm.Mode = [System.Security.Cryptography.CipherMode]::ECB
            $oTransform = $oAlgorithm.CreateEncryptor()
            $aCounter = [byte[]]$InitializationVector.Clone()
        }
        "CBC" {
            $oAlgorithm.Mode = [System.Security.Cryptography.CipherMode]::CBC
            $oAlgorithm.IV = $InitializationVector
            $oTransform = if ($Decrypt) { $oAlgorithm.CreateDecryptor() } else { $oAlgorithm.CreateEncryptor() }
        }
        "ECB" {
            $oAlgorithm.Mode = [System.Security.Cryptography.CipherMode]::ECB
            $oTransform = if ($Decrypt) { $oAlgorithm.CreateDecryptor() } else { $oAlgorithm.CreateEncryptor() }
        }
    }
    return [pscustomobject]@{
        PSTypeName = "PSSomeCryptoThings.Cipher"
        Algorithm  = $Algorithm
        Mode       = $Mode
        BlockSize  = $iBlockSize
        Transform  = $oTransform
        Counter    = $aCounter
        Provider   = $oAlgorithm
    }
}
