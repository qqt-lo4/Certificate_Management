function Invoke-CryptoBcryptHash {
    <#
    .SYNOPSIS
        bcrypt_hash of bcrypt_pbkdf, in PowerShell (internal, fallback of the native helper).

    .DESCRIPTION
        Blowfish state expanded with the hashed salt and passphrase (64 rounds), then 64 encryptions
        of "OxychromaticBlowfishSwatDynamite". 32-bit words are held in Int64 and masked.

    .PARAMETER Sha2Pass
        SHA-512 of the passphrase.

    .PARAMETER Sha2Salt
        SHA-512 of the salt and counter.

    .OUTPUTS
        System.Byte[] (32 bytes).

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param([byte[]]$Sha2Pass, [byte[]]$Sha2Salt)
    $oState = Get-CryptoBlowfishInitialState
    $P = New-Object long[] 18; for ($i = 0; $i -lt 18; $i++) { $P[$i] = [long]$oState.P[$i] }
    $S = New-Object long[] 1024; for ($i = 0; $i -lt 1024; $i++) { $S[$i] = [long]$oState.S[$i] }
    $M = [long]4294967295
    $aPass = New-Object long[] 16
    $aSalt = New-Object long[] 16
    for ($i = 0; $i -lt 16; $i++) {
        $aPass[$i] = ([long]$Sha2Pass[4 * $i] -shl 24) -bor ([long]$Sha2Pass[4 * $i + 1] -shl 16) -bor ([long]$Sha2Pass[4 * $i + 2] -shl 8) -bor [long]$Sha2Pass[4 * $i + 3]
        $aSalt[$i] = ([long]$Sha2Salt[4 * $i] -shl 24) -bor ([long]$Sha2Salt[4 * $i + 1] -shl 16) -bor ([long]$Sha2Salt[4 * $i + 2] -shl 8) -bor [long]$Sha2Salt[4 * $i + 3]
    }
    # Expand(key, data): data = $null for expand0state
    $sbExpand = {
        param($aKeyW, $aDataW)
        for ($i = 0; $i -lt 18; $i++) { $P[$i] = $P[$i] -bxor $aKeyW[$i % 16] }
        $l = [long]0; $r = [long]0; $d = 0
        for ($i = 0; $i -lt 1042; $i += 2) {
            if ($null -ne $aDataW) { $l = $l -bxor $aDataW[$d]; $r = $r -bxor $aDataW[$d + 1]; $d = ($d + 2) % 16 }
            $l = $l -bxor $P[0]
            for ($k = 1; $k -le 16; $k += 2) {
                $r = $r -bxor (((((($S[$l -shr 24] + $S[256 + (($l -shr 16) -band 255)]) -band $M) -bxor $S[512 + (($l -shr 8) -band 255)]) + $S[768 + ($l -band 255)]) -band $M) -bxor $P[$k])
                $l = $l -bxor (((((($S[$r -shr 24] + $S[256 + (($r -shr 16) -band 255)]) -band $M) -bxor $S[512 + (($r -shr 8) -band 255)]) + $S[768 + ($r -band 255)]) -band $M) -bxor $P[$k + 1])
            }
            $t = $r -bxor $P[17]; $r = $l; $l = $t
            if ($i -lt 18) { $P[$i] = $l; $P[$i + 1] = $r } else { $S[$i - 18] = $l; $S[$i - 17] = $r }
        }
    }
    . $sbExpand $aPass $aSalt
    for ($n = 0; $n -lt 64; $n++) { . $sbExpand $aSalt $null; . $sbExpand $aPass $null }
    $aText = [System.Text.Encoding]::ASCII.GetBytes("OxychromaticBlowfishSwatDynamite")
    $aC = New-Object long[] 8
    for ($i = 0; $i -lt 8; $i++) { $aC[$i] = ([long]$aText[4 * $i] -shl 24) -bor ([long]$aText[4 * $i + 1] -shl 16) -bor ([long]$aText[4 * $i + 2] -shl 8) -bor [long]$aText[4 * $i + 3] }
    for ($n = 0; $n -lt 64; $n++) {
        for ($b = 0; $b -lt 8; $b += 2) {
            $l = $aC[$b] -bxor $P[0]; $r = $aC[$b + 1]
            for ($k = 1; $k -le 16; $k += 2) {
                $r = $r -bxor (((((($S[$l -shr 24] + $S[256 + (($l -shr 16) -band 255)]) -band $M) -bxor $S[512 + (($l -shr 8) -band 255)]) + $S[768 + ($l -band 255)]) -band $M) -bxor $P[$k])
                $l = $l -bxor (((((($S[$r -shr 24] + $S[256 + (($r -shr 16) -band 255)]) -band $M) -bxor $S[512 + (($r -shr 8) -band 255)]) + $S[768 + ($r -band 255)]) -band $M) -bxor $P[$k + 1])
            }
            $aC[$b] = $r -bxor $P[17]; $aC[$b + 1] = $l
        }
    }
    $aOut = New-Object byte[] 32
    for ($i = 0; $i -lt 8; $i++) {
        $aOut[4 * $i] = [byte]($aC[$i] -band 255)
        $aOut[4 * $i + 1] = [byte](($aC[$i] -shr 8) -band 255)
        $aOut[4 * $i + 2] = [byte](($aC[$i] -shr 16) -band 255)
        $aOut[4 * $i + 3] = [byte](($aC[$i] -shr 24) -band 255)
    }
    return ,$aOut
}
