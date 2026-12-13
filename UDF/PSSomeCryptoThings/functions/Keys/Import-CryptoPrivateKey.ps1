function Import-CryptoPrivateKey {
    <#
    .SYNOPSIS
        Reads a PEM private key: PKCS#1 RSA, SEC 1 EC, PKCS#8 (RSA, EC, Ed25519), encrypted or not.

    .DESCRIPTION
        Supported encryptions: legacy PEM ("Proc-Type: 4,ENCRYPTED", AES-128/192/256-CBC and
        DES-EDE3-CBC, key derived with EVP_BytesToKey) and PKCS#8 PBES2 (PBKDF2 with HMAC-SHA1/256/
        384/512, AES-CBC or DES-EDE3-CBC). OpenSSH and PuTTY formats are read by Import-SshKey
        (PSSomeSshThings).

    .PARAMETER Path
        Key file.

    .PARAMETER Text
        PEM text, instead of Path.

    .PARAMETER Passphrase
        Passphrase of an encrypted key (SecureString or string).

    .OUTPUTS
        PSCustomObject (PSSomeCryptoThings.PrivateKey):
          RSA: N, E, D, P, Q, DP, DQ, QInv; ECDSA: Curve, D, PublicKey; Ed25519: Seed, PublicKey.

    .EXAMPLE
        $oKey = Import-CryptoPrivateKey -Path .\server.key -Passphrase (Read-Host -AsSecureString)

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    [CmdletBinding(DefaultParameterSetName = "Path")]
    Param(
        [Parameter(Mandatory, Position = 0, ParameterSetName = "Path")]
        [string]$Path,
        [Parameter(Mandatory, ParameterSetName = "Text")]
        [string]$Text,
        [object]$Passphrase
    )
    if ($PSCmdlet.ParameterSetName -eq "Path") { $Text = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $Path).ProviderPath) }
    $oPem = ConvertFrom-CryptoPem $Text
    $aData = $oPem.Data
    $aPassword = ConvertTo-CryptoPassphraseBytes $Passphrase

    if ($oPem.Headers["Proc-Type"] -match "ENCRYPTED") {
        if ($null -eq $aPassword) { throw "The key is encrypted: a passphrase is needed." }
        $sCipher, $sIV = $oPem.Headers["DEK-Info"] -split ","
        $aIV = ConvertFrom-CryptoHex $sIV.Trim()
        $sAlgorithm, $iKeyLength = switch ($sCipher.Trim().ToUpperInvariant()) {
            "AES-128-CBC"  { "AES", 16 }
            "AES-192-CBC"  { "AES", 24 }
            "AES-256-CBC"  { "AES", 32 }
            "DES-EDE3-CBC" { "TripleDES", 24 }
            default { throw "Unsupported PEM encryption: $sCipher." }
        }
        $aKey = Get-CryptoEvpBytesToKey -Password $aPassword -Salt (Get-CryptoSubBytes $aIV 0 8) -Length $iKeyLength
        $aData = Invoke-CryptoCbcDecrypt -Algorithm $sAlgorithm -Key $aKey -InitializationVector $aIV -Data $aData
    }

    switch ($oPem.Label) {
        "RSA PRIVATE KEY" { return (ConvertFrom-CryptoPkcs1RsaKey $aData) }
        "EC PRIVATE KEY"  { return (ConvertFrom-CryptoSec1EcKey $aData) }
        "PRIVATE KEY"     { return (ConvertFrom-CryptoPkcs8Key $aData) }
        "ENCRYPTED PRIVATE KEY" {
            if ($null -eq $aPassword) { throw "The key is encrypted: a passphrase is needed." }
            return (ConvertFrom-CryptoPkcs8Key (Unprotect-CryptoPkcs8Key $aData $aPassword))
        }
        "OPENSSH PRIVATE KEY" { throw "OpenSSH private keys are read by Import-SshKey (PSSomeSshThings)." }
    }
    throw "Unsupported PEM block: $($oPem.Label)."
}
