function Invoke-CryptoBcryptPbkdf {
    <#
    .SYNOPSIS
        Derives a key with bcrypt_pbkdf (OpenSSH private key format).

    .DESCRIPTION
        The derivation of passphrase-protected OpenSSH keys ("openssh-key-v1", kdf "bcrypt").
        Uses the native helper when available (fraction of a second); the PowerShell fallback takes
        about 2.5 s per round (40 s for the 16 rounds of ssh-keygen) and shows a progress bar.

    .PARAMETER Password
        Passphrase bytes (not empty).

    .PARAMETER Salt
        Salt from the key file.

    .PARAMETER Length
        Number of bytes to derive (key + IV of the cipher).

    .PARAMETER Rounds
        Number of rounds from the key file.

    .OUTPUTS
        System.Byte[]

    .EXAMPLE
        Invoke-CryptoBcryptPbkdf -Password $aPass -Salt $aSalt -Length 48 -Rounds 16

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [byte[]]$Password,
        [Parameter(Mandatory, Position = 1)]
        [byte[]]$Salt,
        [Parameter(Mandatory, Position = 2)]
        [ValidateRange(1, 1024)]
        [int]$Length,
        [Parameter(Mandatory, Position = 3)]
        [ValidateRange(1, 1000000)]
        [int]$Rounds
    )
    if ($Password.Length -eq 0) { throw "Invoke-CryptoBcryptPbkdf : the passphrase cannot be empty." }
    $oState = Get-CryptoBlowfishInitialState
    $oNative = Get-CryptoNativeType "Bcrypt"
    if ($null -ne $oNative) {
        return ,$oNative::Pbkdf($Password, $Salt, $Length, $Rounds, $oState.P, $oState.S)
    }

    $iStride = [int][Math]::Floor(($Length + 31) / 32)
    $iAmount = [int][Math]::Floor(($Length + $iStride - 1) / $iStride)
    $iSteps = $iStride * $Rounds
    Write-Warning "bcrypt_pbkdf in PowerShell ($iSteps steps, about $([int]($iSteps * 1.2)) s): the native helper is not available (Get-CryptoNativeAcceleration -Verbose)."
    $aSha2Pass = Get-CryptoHash SHA512 $Password
    $aKey = New-Object byte[] $Length
    $iRemaining = $Length; $iCount = 1; $iStep = 0
    while ($iRemaining -gt 0) {
        $aTmp = Invoke-CryptoBcryptHash $aSha2Pass (Get-CryptoHash SHA512 (Join-CryptoBytes $Salt ([byte[]]@((($iCount -shr 24) -band 255), (($iCount -shr 16) -band 255), (($iCount -shr 8) -band 255), ($iCount -band 255)))))
        $aOut = $aTmp
        $iStep++
        Write-Progress -Activity "Decrypting the private key (bcrypt_pbkdf)" -PercentComplete ([int]($iStep * 100 / $iSteps))
        for ($r = 1; $r -lt $Rounds; $r++) {
            $aTmp = Invoke-CryptoBcryptHash $aSha2Pass (Get-CryptoHash SHA512 $aTmp)
            $aOut = Invoke-CryptoXor $aOut $aTmp
            $iStep++
            Write-Progress -Activity "Decrypting the private key (bcrypt_pbkdf)" -PercentComplete ([int]($iStep * 100 / $iSteps))
        }
        if ($iAmount -gt $iRemaining) { $iAmount = $iRemaining }
        $i = 0
        while ($i -lt $iAmount) {
            $iDest = $i * $iStride + ($iCount - 1)
            if ($iDest -ge $Length) { break }
            $aKey[$iDest] = $aOut[$i]
            $i++
        }
        $iRemaining -= $i
        $iCount++
    }
    Write-Progress -Activity "Decrypting the private key (bcrypt_pbkdf)" -Completed
    return ,$aKey
}
