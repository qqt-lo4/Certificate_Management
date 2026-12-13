function Get-CryptoNativeType {
    <#
    .SYNOPSIS
        Returns the type of a native helper, or $null when it is not available or disabled.

    .PARAMETER Name
        AesCtr, Bcrypt or Argon2.

    .OUTPUTS
        System.Type or $null.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Name
    )
    if (-not $script:CryptoNativeTried) { Initialize-CryptoNative }
    if ($script:CryptoNativeMode -eq "Disabled") { return $null }
    return $script:CryptoNativeTypes[$Name]
}
