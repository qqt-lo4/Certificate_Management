function Initialize-CryptoNative {
    <#
    .SYNOPSIS
        Compiles and checks the native (C#) helpers of PSSomeCryptoThings, once.

    .DESCRIPTION
        Three helpers are compiled with Add-Type from the .cs files next to this script, where the
        speed gain justifies them: the AES-CTR key stream (every SSH packet), bcrypt_pbkdf
        (passphrase-protected OpenSSH keys) and Argon2 (PuTTY PPK v3 keys). Everything else is
        written in PowerShell.

        Each helper is checked against known test vectors before being used; a helper that fails
        to compile (AppLocker, Constrained Language Mode...) or to pass its test is left aside and
        the PowerShell implementation is used instead (Argon2 has none: it would take hours).

    .PARAMETER Force
        Try again even if a previous attempt was made.

    .OUTPUTS
        None.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [switch]$Force
    )
    if ($script:CryptoNativeTried -and -not $Force) { return }
    $script:CryptoNativeTried = $true
    $script:CryptoNativeTypes = @{}
    $script:CryptoNativeErrors = @{}
    if ($script:CryptoNativeMode -eq "Disabled") { return }

    foreach ($sName in "AesCtr", "Bcrypt", "Argon2") {
        $sTypeName = "PSSomeCryptoThings.Native.$sName"
        $oType = $sTypeName -as [type]
        if ($null -eq $oType) {
            try {
                $sSource = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot "$sName.cs"))
                Add-Type -TypeDefinition $sSource -Language CSharp -ErrorAction Stop
                $oType = $sTypeName -as [type]
            } catch {
                $script:CryptoNativeErrors[$sName] = "Compilation failed: $($_.Exception.Message)"
                Write-Verbose "PSSomeCryptoThings: native $sName not available: $($_.Exception.Message)"
                continue
            }
        }
        try {
            if (Test-CryptoNativeType -Name $sName -Type $oType) {
                $script:CryptoNativeTypes[$sName] = $oType
            } else {
                $script:CryptoNativeErrors[$sName] = "Self-test failed"
                Write-Verbose "PSSomeCryptoThings: native $sName failed its self-test, PowerShell is used."
            }
        } catch {
            $script:CryptoNativeErrors[$sName] = "Self-test error: $($_.Exception.Message)"
        }
    }
}
