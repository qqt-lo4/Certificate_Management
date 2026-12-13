function Set-CryptoNativeAcceleration {
    <#
    .SYNOPSIS
        Enables or disables the native (C#) helpers of PSSomeCryptoThings.

    .DESCRIPTION
        When disabled, everything runs in PowerShell: slower for AES-CTR and bcrypt, and PuTTY PPK
        v3 keys (Argon2) can no longer be decrypted.

    .PARAMETER Enabled
        $true to enable (default state), $false to disable.

    .OUTPUTS
        None.

    .EXAMPLE
        Set-CryptoNativeAcceleration -Enabled $false

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [bool]$Enabled
    )
    if ($Enabled) {
        $script:CryptoNativeMode = "Auto"
        Initialize-CryptoNative -Force
    } else {
        $script:CryptoNativeMode = "Disabled"
    }
}
