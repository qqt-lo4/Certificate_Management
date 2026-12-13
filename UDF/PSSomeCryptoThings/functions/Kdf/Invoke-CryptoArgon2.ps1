function Invoke-CryptoArgon2 {
    <#
    .SYNOPSIS
        Computes an Argon2d, Argon2i or Argon2id tag (RFC 9106, version 0x13).

    .DESCRIPTION
        Needs the native helper (Get-CryptoNativeAcceleration): Argon2 is memory-hard and would take
        hours in PowerShell. Used for PuTTY PPK v3 keys.

    .PARAMETER Type
        Argon2d, Argon2i or Argon2id.

    .PARAMETER Password
        Password bytes.

    .PARAMETER Salt
        Salt.

    .PARAMETER Iterations
        Number of passes (t).

    .PARAMETER MemoryKiB
        Memory in KiB (m).

    .PARAMETER Parallelism
        Number of lanes (p).

    .PARAMETER Length
        Tag length in bytes.

    .PARAMETER Secret
        Optional secret key K.

    .PARAMETER AssociatedData
        Optional associated data X.

    .OUTPUTS
        System.Byte[]

    .EXAMPLE
        Invoke-CryptoArgon2 -Type Argon2id -Password $aPass -Salt $aSalt -Iterations 13 -MemoryKiB 8192 -Parallelism 1 -Length 80

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory)]
        [ValidateSet("Argon2d", "Argon2i", "Argon2id")]
        [string]$Type,
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [byte[]]$Password,
        [Parameter(Mandatory)]
        [byte[]]$Salt,
        [Parameter(Mandatory)]
        [ValidateRange(1, 100000)]
        [int]$Iterations,
        [Parameter(Mandatory)]
        [ValidateRange(8, 4194304)]
        [int]$MemoryKiB,
        [Parameter(Mandatory)]
        [ValidateRange(1, 255)]
        [int]$Parallelism,
        [Parameter(Mandatory)]
        [ValidateRange(4, 1024)]
        [int]$Length,
        [byte[]]$Secret = @(),
        [byte[]]$AssociatedData = @()
    )
    $oNative = Get-CryptoNativeType "Argon2"
    if ($null -eq $oNative) {
        throw "Argon2 needs the native helper of PSSomeCryptoThings, which is not available here (Get-CryptoNativeAcceleration -Verbose)."
    }
    $iType = @{ Argon2d = 0; Argon2i = 1; Argon2id = 2 }[$Type]
    return ,$oNative::Hash($iType, $Password, $Salt, [byte[]]$Secret, [byte[]]$AssociatedData, $Iterations, $MemoryKiB, $Parallelism, $Length)
}
