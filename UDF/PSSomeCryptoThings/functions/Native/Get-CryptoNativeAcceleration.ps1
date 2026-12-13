function Get-CryptoNativeAcceleration {
    <#
    .SYNOPSIS
        Shows which native (C#) helpers of PSSomeCryptoThings are in use.

    .DESCRIPTION
        Native helpers are compiled on first use and checked against test vectors. Use -Verbose to
        see why one is not available.

    .OUTPUTS
        PSCustomObject per helper: Name, Enabled, Detail.

    .EXAMPLE
        Get-CryptoNativeAcceleration | Format-Table

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    [CmdletBinding()]
    Param()
    if (-not $script:CryptoNativeTried) { Initialize-CryptoNative }
    $hPurpose = @{
        AesCtr = "AES-CTR key stream (SSH packets)"
        Bcrypt = "bcrypt_pbkdf (passphrase-protected OpenSSH keys)"
        Argon2 = "Argon2 (PuTTY PPK v3 keys)"
    }
    foreach ($sName in "AesCtr", "Bcrypt", "Argon2") {
        $bEnabled = ($script:CryptoNativeMode -ne "Disabled") -and $script:CryptoNativeTypes.ContainsKey($sName)
        $sDetail = if ($script:CryptoNativeMode -eq "Disabled") { "Disabled" } elseif ($bEnabled) { "Native" } else { $script:CryptoNativeErrors[$sName] }
        if (-not $bEnabled) { Write-Verbose "$sName : $sDetail" }
        [pscustomobject]@{ Name = $sName; Purpose = $hPurpose[$sName]; Enabled = $bEnabled; Detail = $sDetail }
    }
}
