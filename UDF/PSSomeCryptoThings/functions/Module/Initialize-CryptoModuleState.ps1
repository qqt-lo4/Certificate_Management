function Initialize-CryptoModuleState {
    <#
    .SYNOPSIS
        Initializes the module-wide state of PSSomeCryptoThings.

    .DESCRIPTION
        Called once by the module loader. Creates the random number generator, the constants of
        Curve25519 / Ed25519, and the state of the optional native (C#) acceleration. The NIST
        curves and the Blowfish tables are built on first use.

        Native acceleration is enabled by default; it is disabled when the environment variable
        PSSOMECRYPTOTHINGS_NATIVE is set to 0 before the module is imported.

    .OUTPUTS
        None.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    $script:CryptoRng = [System.Security.Cryptography.RandomNumberGenerator]::Create()

    # Curve25519 / Ed25519 (RFC 7748, RFC 8032)
    $script:P25519 = [bigint]::Pow(2, 255) - 19
    $script:EdL = [bigint]::Pow(2, 252) + [bigint]::Parse("27742317777372353535851937790883648493")
    $oInv121666 = [bigint]::ModPow([bigint]121666, $script:P25519 - 2, $script:P25519)
    $script:EdD = [bigint]::Remainder([bigint](-121665) * $oInv121666, $script:P25519) + $script:P25519
    $script:EdD = [bigint]::Remainder($script:EdD, $script:P25519)
    $script:EdSqrtM1 = [bigint]::ModPow([bigint]2, [bigint]::Divide($script:P25519 - 1, 4), $script:P25519)
    $oGy = [bigint]::Remainder([bigint]4 * [bigint]::ModPow([bigint]5, $script:P25519 - 2, $script:P25519), $script:P25519)
    $oGx = Get-CryptoEdRecoverX -Y $oGy -Sign 0
    $script:EdG = @($oGx, $oGy, [bigint]::One, [bigint]::Remainder($oGx * $oGy, $script:P25519))

    $script:CryptoCurves = $null
    $script:BlowfishP = $null
    $script:BlowfishS = $null

    $script:CryptoNativeMode = if ($env:PSSOMECRYPTOTHINGS_NATIVE -eq "0") { "Disabled" } else { "Auto" }
    $script:CryptoNativeTried = $false
    $script:CryptoNativeTypes = @{}
    $script:CryptoNativeErrors = @{}
}
