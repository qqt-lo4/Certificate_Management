@{
    # Module manifest for PSSomeCryptoThings

    # Script module associated with this manifest
    RootModule        = 'PSSomeCryptoThings.psm1'

    # Version number of this module
    ModuleVersion     = '1.0.0'

    # ID used to uniquely identify this module
    GUID              = 'e5c05fed-4575-4769-8e20-5b3c08450e0a'

    # Author of this module
    Author            = 'Loïc Ade'

    # Description of the functionality provided by this module
    Description       = 'Cryptographic algorithms in PowerShell without third-party DLL: NIST curves (ECDH, ECDSA), X25519, Ed25519, RSA PKCS#1, AES-CTR/CBC, bcrypt_pbkdf, Argon2, PEM / PKCS#8 private keys.'

    # Minimum version of PowerShell required by this module
    PowerShellVersion = '5.1'

    # Functions to export from this module
    FunctionsToExport = '*'

    # Cmdlets to export from this module
    CmdletsToExport   = @()

    # Variables to export from this module
    VariablesToExport  = @()

    # Aliases to export from this module
    AliasesToExport    = @()

    # Private data to pass to the module specified in RootModule
    PrivateData       = @{
        PSData = @{
            Tags       = @('Cryptography', 'Curve25519', 'Ed25519', 'ECDSA', 'RSA', 'AES', 'bcrypt', 'Argon2')
            ProjectUri = ''
        }
    }
}
