function New-CryptoEcdsaSignature {
    <#
    .SYNOPSIS
        Signs data with ECDSA on a NIST curve (deterministic nonce, RFC 6979).

    .DESCRIPTION
        The data is hashed with the hash of the curve (SHA-256 / SHA-384 / SHA-512, as SSH does),
        unless -HashAlgorithm says otherwise. The nonce k is derived from the key and the hash
        (RFC 6979), so the signature does not depend on the quality of a random generator.

    .PARAMETER Curve
        Curve name or object.

    .PARAMETER PrivateKey
        The private scalar.

    .PARAMETER Data
        Data to sign (hashed here).

    .PARAMETER HashAlgorithm
        Hash to use instead of the curve hash.

    .OUTPUTS
        PSCustomObject: R, S (BigInteger).

    .EXAMPLE
        $oSig = New-CryptoEcdsaSignature -Curve nistp256 -PrivateKey $oKey.D -Data $aData

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [object]$Curve,
        [Parameter(Mandatory, Position = 1)]
        [System.Numerics.BigInteger]$PrivateKey,
        [Parameter(Mandatory, Position = 2)]
        [AllowEmptyCollection()]
        [byte[]]$Data,
        [ValidateSet("SHA1", "SHA256", "SHA384", "SHA512")]
        [string]$HashAlgorithm
    )
    $oCurve = if ($Curve -is [string]) { Get-CryptoCurve $Curve } else { $Curve }
    $sHash = if ($HashAlgorithm) { $HashAlgorithm } else { $oCurve.Hash }
    $aHash = Get-CryptoHash -Algorithm $sHash -Data $Data
    $oN = $oCurve.N
    $oE = Get-CryptoEcdsaHashInteger $oCurve $aHash

    # RFC 6979 section 3.2
    $iOrderBits = Get-CryptoBitLength $oN
    $iOrderBytes = [int][Math]::Ceiling($iOrderBits / 8)
    $aX = ConvertFrom-CryptoBigInteger $PrivateKey $iOrderBytes
    $aH1 = ConvertFrom-CryptoBigInteger ([bigint]::Remainder($oE, $oN)) $iOrderBytes
    $iHashLength = $aHash.Length
    $aV = [byte[]](,1 * $iHashLength)
    $aK = New-Object byte[] $iHashLength
    $aK = Get-CryptoHmac $sHash $aK (Join-CryptoBytes $aV ([byte[]]@(0)) $aX $aH1)
    $aV = Get-CryptoHmac $sHash $aK $aV
    $aK = Get-CryptoHmac $sHash $aK (Join-CryptoBytes $aV ([byte[]]@(1)) $aX $aH1)
    $aV = Get-CryptoHmac $sHash $aK $aV
    while ($true) {
        $oT = New-Object System.IO.MemoryStream
        while ($oT.Length * 8 -lt $iOrderBits) {
            $aV = Get-CryptoHmac $sHash $aK $aV
            $oT.Write($aV, 0, $aV.Length)
        }
        $aT = $oT.ToArray()
        $oNonce = ConvertTo-CryptoBigInteger $aT
        if (($aT.Length * 8) -gt $iOrderBits) { $oNonce = $oNonce -shr (($aT.Length * 8) - $iOrderBits) }
        if ($oNonce.Sign -gt 0 -and $oNonce -lt $oN) {
            $oPoint = Invoke-CryptoEcMultiply -Curve $oCurve -Scalar $oNonce
            $oR = [bigint]::Remainder($oPoint.X, $oN)
            if (-not $oR.IsZero) {
                $oS = [bigint]::Remainder((Get-CryptoModularInverse $oNonce $oN) * ($oE + $oR * $PrivateKey), $oN)
                if (-not $oS.IsZero) { return [pscustomobject]@{ R = $oR; S = $oS } }
            }
        }
        $aK = Get-CryptoHmac $sHash $aK (Join-CryptoBytes $aV ([byte[]]@(0)))
        $aV = Get-CryptoHmac $sHash $aK $aV
    }
}
