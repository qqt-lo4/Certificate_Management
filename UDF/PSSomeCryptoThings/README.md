# PSSomeCryptoThings

PowerShell module implementing the cryptography an SSH client needs, without any third-party DLL: NIST curves (ECDH, ECDSA with RFC 6979 nonces), X25519 and Ed25519, RSA PKCS#1 v1.5 signatures, AES-CTR/CBC and 3DES-CBC, PBKDF2, bcrypt_pbkdf, Argon2, and reading of PEM / PKCS#1 / SEC 1 / PKCS#8 private keys (encrypted or not).

It is the cryptographic base of [PSSomeSshThings](../PSSomeSshThings), and can be used on its own.

## Requirements

- Windows PowerShell 5.1 or PowerShell 7+
- No external dependency: everything is PowerShell over .NET (`System.Numerics.BigInteger`, `System.Security.Cryptography`)

## Installation

Import the module from the `UDF` directory:

```powershell
Import-Module "S:\Scripts\PowerShell\UDF\PSSomeCryptoThings"
```

## Native (C#) helpers

The module is written in PowerShell. C# is used only where measurements showed that PowerShell is far too slow. The C# source is compiled with `Add-Type` on first use and checked against known test vectors before use:

| Helper | Why | Without it |
|---|---|---|
| `AesCtr.cs` | AES-CTR key stream: one counter block per 16 bytes, for every SSH packet | PowerShell fallback, much slower on large transfers |
| `Bcrypt.cs` | bcrypt_pbkdf (encrypted OpenSSH keys): about 1.2 s per round in PowerShell | PowerShell fallback with a warning (about 40 s for the usual 16 rounds) |
| `Argon2.cs` | Argon2 (PuTTY PPK v3 keys): megabytes of memory filled with Blake2b | Not available |

```powershell
Get-CryptoNativeAcceleration | Format-Table      # what is compiled and in use
Set-CryptoNativeAcceleration -Enabled $false     # PowerShell code only (tests, comparison)
$env:PSSOMECRYPTOTHINGS_NATIVE = "0"             # same, set before Import-Module
```

## Examples

```powershell
# Read an encrypted PEM key (PKCS#1, SEC 1 or PKCS#8)
$key = Import-CryptoPrivateKey -Path .\server.key -Passphrase (Read-Host -AsSecureString)

# X25519 key agreement
$alice = New-CryptoX25519KeyPair; $bob = New-CryptoX25519KeyPair
$secret = Invoke-CryptoX25519 -Scalar $alice.PrivateKey -U $bob.PublicKey

# Ed25519 signature
$seed = Get-CryptoRandomBytes 32
$sig = New-CryptoEd25519Signature -Seed $seed -Message $data
Test-CryptoEd25519Signature -PublicKey (Get-CryptoEd25519PublicKey $seed) -Message $data -Signature $sig

# AES-256-CTR
$cipher = New-CryptoCipher -Algorithm AES -Mode CTR -Key $key32 -InitializationVector $iv16
$encrypted = Invoke-CryptoCipher $cipher $data
```

## Functions

Functions marked *(internal)* are building blocks of the other functions; they are exported but rarely useful directly.

### Bytes (7)

| Function | Description |
|---|---|
| `ConvertFrom-CryptoHex` | Converts a hexadecimal string to bytes |
| `ConvertTo-CryptoHex` | Converts bytes to a lower case hexadecimal string |
| `Get-CryptoRandomBytes` | Returns cryptographically strong random bytes |
| `Get-CryptoSubBytes` | Returns a copy of a part of a byte array |
| `Invoke-CryptoXor` | XORs two byte arrays of the same length |
| `Join-CryptoBytes` | Concatenates byte arrays |
| `Test-CryptoBytesEqual` | Compares two byte arrays in constant time |

### Numbers (6)

| Function | Description |
|---|---|
| `ConvertFrom-CryptoBigInteger` | Converts a non-negative BigInteger to unsigned bytes of fixed length |
| `ConvertTo-CryptoBigInteger` | Converts unsigned bytes (big or little endian) to a BigInteger |
| `Get-CryptoBitLength` | Returns the number of significant bits of a non-negative integer |
| `Get-CryptoModularInverse` | Returns the inverse of a number modulo a prime |
| `Get-CryptoModulo` | Returns the non-negative remainder of a division |
| `Get-CryptoRandomScalar` | Returns a uniformly distributed random number between 1 and Maximum-1 |

### Hash (3)

| Function | Description |
|---|---|
| `Get-CryptoHash` | Computes a hash (MD5, SHA1, SHA256, SHA384, SHA512) |
| `Get-CryptoHmac` | Computes the HMAC of a message |
| `New-CryptoHmac` | Creates a reusable HMAC object |

### Kdf (6)

| Function | Description |
|---|---|
| `Get-CryptoBlowfishInitialState` | Returns the initial Blowfish state (P-array and S-boxes, digits of pi) |
| `Get-CryptoEvpBytesToKey` | Derives a key and an IV with OpenSSL EVP_BytesToKey (legacy encrypted PEM) |
| `Invoke-CryptoArgon2` | Computes an Argon2d, Argon2i or Argon2id tag (RFC 9106) |
| `Invoke-CryptoBcryptHash` | bcrypt_hash in PowerShell *(internal, fallback of the native helper)* |
| `Invoke-CryptoBcryptPbkdf` | Derives a key with bcrypt_pbkdf (OpenSSH private key format) |
| `Invoke-CryptoPbkdf2` | Derives a key with PBKDF2 (RFC 8018), HMAC-SHA1/256/384/512 |

### Symmetric (4)

| Function | Description |
|---|---|
| `New-CryptoCipher` | Creates a stateful block cipher (AES or TripleDES; CTR, CBC or ECB) |
| `Invoke-CryptoCipher` | Encrypts or decrypts data with a cipher made by `New-CryptoCipher` |
| `Invoke-CryptoCbcDecrypt` | Decrypts a whole CBC message with PKCS#7 padding |
| `Invoke-CryptoCtrTransform` | CTR mode in PowerShell *(internal, fallback of the native helper)* |

### EllipticCurve (12)

| Function | Description |
|---|---|
| `Get-CryptoCurve` | Returns the parameters of a NIST prime curve (P-256, P-384, P-521) |
| `New-CryptoEcKeyPair` | Generates an ephemeral key pair on a NIST curve |
| `Invoke-CryptoEcdh` | Computes an ECDH shared secret |
| `New-CryptoEcdsaSignature` | Signs data with ECDSA (deterministic nonce, RFC 6979) |
| `Test-CryptoEcdsaSignature` | Verifies an ECDSA signature |
| `Invoke-CryptoEcMultiply` | Multiplies a point by a scalar |
| `ConvertFrom-CryptoEcPoint` | Decodes an uncompressed point and checks that it is on the curve |
| `ConvertTo-CryptoEcPoint` | Encodes a point in uncompressed form (0x04 \|\| X \|\| Y) |
| `ConvertTo-CryptoEcAffine` | Converts a Jacobian point to affine coordinates *(internal)* |
| `Get-CryptoEcdsaHashInteger` | Converts a hash to the ECDSA integer e *(internal)* |
| `Invoke-CryptoEcAddAffine` | Adds an affine point to a Jacobian point *(internal)* |
| `Invoke-CryptoEcDouble` | Doubles a point in Jacobian coordinates *(internal)* |

### Curve25519 (10)

| Function | Description |
|---|---|
| `Invoke-CryptoX25519` | X25519 function of RFC 7748 (Diffie-Hellman on Curve25519) |
| `New-CryptoX25519KeyPair` | Generates an ephemeral X25519 key pair |
| `Get-CryptoEd25519PublicKey` | Computes the Ed25519 public key of a 32-byte seed (RFC 8032) |
| `New-CryptoEd25519Signature` | Signs a message with Ed25519 |
| `Test-CryptoEd25519Signature` | Verifies an Ed25519 signature |
| `ConvertFrom-CryptoEdPoint` | Decodes a 32-byte Ed25519 point *(internal)* |
| `ConvertTo-CryptoEdBytes` | Encodes an Ed25519 point on 32 bytes *(internal)* |
| `Get-CryptoEdRecoverX` | Recovers the x coordinate of a point *(internal)* |
| `Invoke-CryptoEdAdd` | Adds two points in extended coordinates *(internal)* |
| `Invoke-CryptoEdMultiply` | Multiplies a point by a scalar *(internal)* |

### Rsa (3)

| Function | Description |
|---|---|
| `New-CryptoRsaSignature` | Signs data with RSA PKCS#1 v1.5 (CRT) |
| `Test-CryptoRsaSignature` | Verifies an RSA PKCS#1 v1.5 signature |
| `Get-CryptoRsaPkcs1Encoding` | Builds the EMSA-PKCS1-v1_5 encoding *(internal)* |

### Keys (11)

| Function | Description |
|---|---|
| `Import-CryptoPrivateKey` | Reads a PEM private key: PKCS#1 RSA, SEC 1 EC, PKCS#8 (RSA, EC, Ed25519), encrypted or not |
| `ConvertFrom-CryptoPem` | Extracts the first PEM block of a text: label, headers and DER bytes |
| `Read-CryptoDerElement` | Reads one DER (ASN.1) element at a given position |
| `Get-CryptoDerChildren` | Returns the elements inside a constructed DER element |
| `Get-CryptoDerValue` | Returns the value of a DER element as bytes, integer or OID |
| `ConvertFrom-CryptoCurveOid` | Returns the curve name of a named-curve OID *(internal)* |
| `ConvertFrom-CryptoPkcs1RsaKey` | Reads a PKCS#1 RSAPrivateKey *(internal)* |
| `ConvertFrom-CryptoPkcs8Key` | Reads a PKCS#8 PrivateKeyInfo *(internal)* |
| `ConvertFrom-CryptoSec1EcKey` | Reads a SEC 1 ECPrivateKey *(internal)* |
| `ConvertTo-CryptoPassphraseBytes` | Converts a passphrase (SecureString or string) to UTF-8 bytes *(internal)* |
| `Unprotect-CryptoPkcs8Key` | Decrypts a PBES2 EncryptedPrivateKeyInfo *(internal)* |

### Native (5)

| Function | Description |
|---|---|
| `Get-CryptoNativeAcceleration` | Shows which native (C#) helpers are in use |
| `Set-CryptoNativeAcceleration` | Enables or disables the native helpers |
| `Get-CryptoNativeType` | Returns the type of a native helper, or $null *(internal)* |
| `Initialize-CryptoNative` | Compiles and checks the native helpers, once *(internal)* |
| `Test-CryptoNativeType` | Checks a compiled helper against known answers *(internal)* |

### Module (1)

| Function | Description |
|---|---|
| `Initialize-CryptoModuleState` | Initializes the module-wide state (random generator, Curve25519 constants) *(internal)* |

## Security notes

- The code follows the standards and is checked against their test vectors (RFC 7748, RFC 8032, RFC 6979, RFC 9106, NIST SP 800-38A, bcrypt_pbkdf), but it has not been audited.
- Big-integer arithmetic in PowerShell is not constant-time: do not use the module where an attacker can measure timings of operations on long-term private keys at scale. In SSH, the client signs once per connection, which limits this exposure.

## Tests

`tests\Test-CryptoThings.ps1` checks the module against published test vectors (RFC 7748, RFC 8032, RFC 6979, RFC 6070, NIST SP 800-38A), against .NET (RSA signatures) and the native helpers against the PowerShell code. Its private key part reads the keys made by `PSSomeSshThings\tests\New-SshTestKeys.ps1` (`-KeyFolder` to give another folder) and is skipped without them. Run it with Windows PowerShell 5.1 and PowerShell 7.

## License

This project is licensed under the [PolyForm Noncommercial License 1.0.0](LICENSE).

## Author

Loïc Ade
