function Invoke-CryptoX25519 {
    <#
    .SYNOPSIS
        X25519 function of RFC 7748 (Diffie-Hellman on Curve25519).

    .DESCRIPTION
        Montgomery ladder in PowerShell (about 0.1 s). With the base point 9 as U, returns the public
        key of Scalar; with the peer public key as U, returns the shared secret. An all-zero result
        (low-order peer point) is rejected.

    .PARAMETER Scalar
        32-byte private key (clamped here).

    .PARAMETER U
        32-byte u coordinate; the base point (9) when omitted.

    .OUTPUTS
        System.Byte[] (32 bytes).

    .EXAMPLE
        $aSecret = Invoke-CryptoX25519 -Scalar $aPrivate -U $aServerPublic

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [byte[]]$Scalar,
        [Parameter(Position = 1)]
        [byte[]]$U
    )
    if ($Scalar.Length -ne 32) { throw "Invoke-CryptoX25519 : the scalar must be 32 bytes." }
    if ($null -eq $U) { $U = New-Object byte[] 32; $U[0] = 9 }
    if ($U.Length -ne 32) { throw "Invoke-CryptoX25519 : the u coordinate must be 32 bytes." }
    $p = $script:P25519
    $aK = [byte[]]$Scalar.Clone()
    $aK[0] = $aK[0] -band 248
    $aK[31] = ($aK[31] -band 127) -bor 64
    $aU = [byte[]]$U.Clone()
    $aU[31] = $aU[31] -band 127
    $oX1 = [bigint]::Remainder((ConvertTo-CryptoBigInteger $aU -LittleEndian), $p)
    $oX2 = [bigint]::One; $oZ2 = [bigint]::Zero; $oX3 = $oX1; $oZ3 = [bigint]::One
    $iSwap = 0
    $oA24 = [bigint]121665
    for ($t = 254; $t -ge 0; $t--) {
        $iBit = ([int]$aK[$t -shr 3] -shr ($t -band 7)) -band 1
        if (($iSwap -bxor $iBit) -eq 1) { $oTmp = $oX2; $oX2 = $oX3; $oX3 = $oTmp; $oTmp = $oZ2; $oZ2 = $oZ3; $oZ3 = $oTmp }
        $iSwap = $iBit
        $oA = $oX2 + $oZ2
        $oAA = [bigint]::Remainder($oA * $oA, $p)
        $oB = $oX2 - $oZ2
        $oBB = [bigint]::Remainder($oB * $oB, $p)
        $oE = $oAA - $oBB
        $oC = $oX3 + $oZ3
        $oD = $oX3 - $oZ3
        $oDA = [bigint]::Remainder($oD * $oA, $p)
        $oCB = [bigint]::Remainder($oC * $oB, $p)
        $oSum = $oDA + $oCB
        $oDiff = $oDA - $oCB
        $oX3 = [bigint]::Remainder($oSum * $oSum, $p)
        $oZ3 = [bigint]::Remainder($oX1 * [bigint]::Remainder($oDiff * $oDiff, $p), $p)
        $oX2 = [bigint]::Remainder($oAA * $oBB, $p)
        $oZ2 = [bigint]::Remainder($oE * ($oAA + $oA24 * $oE), $p)
    }
    if ($iSwap -eq 1) { $oX2 = $oX3; $oZ2 = $oZ3 }
    $oResult = [bigint]::Remainder($oX2 * [bigint]::ModPow($oZ2, $p - 2, $p), $p)
    if ($oResult.Sign -lt 0) { $oResult += $p }
    $aResult = ConvertFrom-CryptoBigInteger $oResult 32 -LittleEndian
    $iOr = 0; foreach ($b in $aResult) { $iOr = $iOr -bor $b }
    if ($iOr -eq 0) { throw "X25519 produced an all-zero shared secret (low-order peer key)." }
    return ,$aResult
}
