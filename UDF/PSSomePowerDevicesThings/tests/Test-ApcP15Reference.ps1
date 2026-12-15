[CmdletBinding()]
Param(
    [Parameter(Mandatory)]
    [string]$CertificatePath,
    [Parameter(Mandatory)]
    [string]$PrivateKeyPath,
    [Parameter(Mandatory)]
    [string]$ReferenceToolPath,
    [System.Security.SecureString]$KeyPassphrase
)

$ErrorActionPreference = 'Stop'
if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) { throw 'This diagnostic requires Windows to restrict access to temporary files.' }
$sCertificatePath = (Resolve-Path -LiteralPath $CertificatePath -ErrorAction Stop).ProviderPath
$sPrivateKeyPath = (Resolve-Path -LiteralPath $PrivateKeyPath -ErrorAction Stop).ProviderPath
$sReferenceToolPath = (Resolve-Path -LiteralPath $ReferenceToolPath -ErrorAction Stop).ProviderPath
$sExpectedToolHash = '674294C01067371FAF28B11D7666BEA415E1418D35784904F4FE2637822150C9'
if ((Get-FileHash -LiteralPath $sReferenceToolPath -Algorithm SHA256).Hash -ne $sExpectedToolHash) {
    throw 'The reference executable does not match the verified apc-p15-tool v1.3.5 Windows amd64 release.'
}
$sProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).ProviderPath
$sOpenSSL = Join-Path $sProjectRoot 'tools\OpenSSL-Win64\openssl.exe'
if (-not (Test-Path -LiteralPath $sOpenSSL -PathType Leaf)) { throw 'The project OpenSSL executable was not found.' }
Import-Module (Join-Path $sProjectRoot 'UDF\PSSomeCryptoThings') -Force -WarningAction SilentlyContinue
Import-Module (Join-Path $sProjectRoot 'UDF\PSSomeCertificatesThings') -Force -WarningAction SilentlyContinue
Import-Module (Join-Path $PSScriptRoot '..') -Force -WarningAction SilentlyContinue

function Get-TestApcRandomRanges {
    Param([byte[]]$Data)
    if ($Data.Length -lt 230) { throw 'The generated P15 is truncated.' }
    $aPayload = Get-ApcP15Content -Data $Data
    $oRoot = Read-DerElement -Data $aPayload -Offset 0
    $aNodes = @(Get-DerChildren -Data $aPayload -Parent $oRoot)
    $aNodes = @(Get-DerChildren -Data $aPayload -Parent $aNodes[1])
    $aNodes = @(Get-DerChildren -Data $aPayload -Parent $aNodes[0])
    $aNodes = @(Get-DerChildren -Data $aPayload -Parent $aNodes[1])
    $aNodes = @(Get-DerChildren -Data $aPayload -Parent $aNodes[0])
    $aNodes = @(Get-DerChildren -Data $aPayload -Parent $aNodes[0])
    $aNodes = @(Get-DerChildren -Data $aPayload -Parent $aNodes[0])
    $aNodes = @(Get-DerChildren -Data $aPayload -Parent $aNodes[2])
    $aNodes = @(Get-DerChildren -Data $aPayload -Parent $aNodes[0])
    if ($aNodes.Count -ne 1 -or $aNodes[0].Tag -ne 0xa4) { throw 'Unexpected P15 protected-key structure.' }
    $aEnvelope = @(Get-DerChildren -Data $aPayload -Parent $aNodes[0])
    if ($aEnvelope.Count -ne 4 -or $aEnvelope[1].Tag -ne 0x31 -or $aEnvelope[2].Tag -ne 0x30 -or $aEnvelope[3].Tag -ne 0x04) {
        throw 'Unexpected P15 authenticated envelope.'
    }
    $aRecipient = @(Get-DerChildren -Data $aPayload -Parent $aEnvelope[1])
    $aRecipient = @(Get-DerChildren -Data $aPayload -Parent $aRecipient[0])
    $aKdf = @(Get-DerChildren -Data $aPayload -Parent $aRecipient[1])
    $aKdfParameters = @(Get-DerChildren -Data $aPayload -Parent $aKdf[1])
    $aWrappingAlgorithm = @(Get-DerChildren -Data $aPayload -Parent $aRecipient[2])
    $aWrappingParameters = @(Get-DerChildren -Data $aPayload -Parent $aWrappingAlgorithm[1])
    $aEncryptedContent = @(Get-DerChildren -Data $aPayload -Parent $aEnvelope[2])
    $aContentAlgorithm = @(Get-DerChildren -Data $aPayload -Parent $aEncryptedContent[1])
    $aContentParameters = @(Get-DerChildren -Data $aPayload -Parent $aContentAlgorithm[1])
    $aContentCipher = @(Get-DerChildren -Data $aPayload -Parent $aContentParameters[0])
    $aRandomElements = @($aKdfParameters[0], $aWrappingParameters[1], $aRecipient[3], $aContentCipher[1], $aEncryptedContent[2], $aEnvelope[3])
    foreach ($oElement in $aRandomElements) {
        if ($oElement.Length -lt 1 -or $oElement.Tag -notin @(0x04, 0x80)) { throw 'Unexpected random-field structure in P15.' }
        [pscustomobject]@{ Start = 228 + $oElement.ContentStart; End = 228 + $oElement.End }
    }
}

function Get-TestApcPrivateKeyDigest {
    Param([byte[]]$Data)
    $aSensitive = [System.Collections.Generic.List[byte[]]]::new()
    $oHash = $null
    try {
        $aPayload = Get-ApcP15Content -Data $Data
        $aSensitive.Add($aPayload)
        $oRoot = Read-DerElement -Data $aPayload -Offset 0
        $aNodes = @(Get-DerChildren -Data $aPayload -Parent $oRoot)
        $aNodes = @(Get-DerChildren -Data $aPayload -Parent $aNodes[1])
        $aNodes = @(Get-DerChildren -Data $aPayload -Parent $aNodes[0])
        $aNodes = @(Get-DerChildren -Data $aPayload -Parent $aNodes[1])
        $aNodes = @(Get-DerChildren -Data $aPayload -Parent $aNodes[0])
        $aNodes = @(Get-DerChildren -Data $aPayload -Parent $aNodes[0])
        $aNodes = @(Get-DerChildren -Data $aPayload -Parent $aNodes[0])
        $aNodes = @(Get-DerChildren -Data $aPayload -Parent $aNodes[2])
        $aNodes = @(Get-DerChildren -Data $aPayload -Parent $aNodes[0])
        $aEnvelope = @(Get-DerChildren -Data $aPayload -Parent $aNodes[0])
        $aRecipient = @(Get-DerChildren -Data $aPayload -Parent $aEnvelope[1])
        $aRecipient = @(Get-DerChildren -Data $aPayload -Parent $aRecipient[0])
        $aKdf = @(Get-DerChildren -Data $aPayload -Parent $aRecipient[1])
        $aKdfParameters = @(Get-DerChildren -Data $aPayload -Parent $aKdf[1])
        if ($aKdfParameters[1].Tag -ne 0x02 -or [BitConverter]::ToString($aKdfParameters[1].Encoded) -ne '02-02-13-88') {
            throw 'Unexpected P15 key-derivation iteration count.'
        }
        $aSalt = [byte[]]$aPayload[$aKdfParameters[0].ContentStart..($aKdfParameters[0].End - 1)]
        $aWrappingAlgorithm = @(Get-DerChildren -Data $aPayload -Parent $aRecipient[2])
        $aWrappingParameters = @(Get-DerChildren -Data $aPayload -Parent $aWrappingAlgorithm[1])
        $aWrapIv = [byte[]]$aPayload[$aWrappingParameters[1].ContentStart..($aWrappingParameters[1].End - 1)]
        $aWrapped = [byte[]]$aPayload[$aRecipient[3].ContentStart..($aRecipient[3].End - 1)]
        if ($aWrapped.Length -lt 16 -or ($aWrapped.Length % 8) -ne 0) { throw 'Invalid P15 wrapped content key.' }
        $aKek = Invoke-CryptoPbkdf2 -Algorithm SHA256 -Password ([Text.Encoding]::ASCII.GetBytes('user')) -Salt $aSalt -Iterations 5000 -Length 24
        $aSensitive.Add($aKek)
        $aDecrypt = {
            Param([byte[]]$Key, [byte[]]$Iv, [byte[]]$Ciphertext)
            $oCipher = [Security.Cryptography.TripleDES]::Create()
            try {
                $oCipher.Mode = [Security.Cryptography.CipherMode]::CBC
                $oCipher.Padding = [Security.Cryptography.PaddingMode]::None
                $oTransform = $oCipher.CreateDecryptor($Key, $Iv)
                try { return ,$oTransform.TransformFinalBlock($Ciphertext, 0, $Ciphertext.Length) }
                finally { $oTransform.Dispose() }
            } finally { $oCipher.Dispose() }
        }
        $iLastBlock = $aWrapped.Length - 8
        $aPreviousBlock = [byte[]]$aWrapped[($iLastBlock - 8)..($iLastBlock - 1)]
        $aLastBlock = [byte[]]$aWrapped[$iLastBlock..($aWrapped.Length - 1)]
        $aSecondIv = & $aDecrypt -Key $aKek -Iv $aPreviousBlock -Ciphertext $aLastBlock
        $aSensitive.Add($aSecondIv)
        $aFirstPass = & $aDecrypt -Key $aKek -Iv $aSecondIv -Ciphertext $aWrapped
        $aSensitive.Add($aFirstPass)
        $aClearWrap = & $aDecrypt -Key $aKek -Iv $aWrapIv -Ciphertext $aFirstPass
        $aSensitive.Add($aClearWrap)
        if ($aClearWrap[0] -ne 16 -or $aClearWrap[1] -ne (255 - $aClearWrap[4]) -or
            $aClearWrap[2] -ne (255 - $aClearWrap[5]) -or $aClearWrap[3] -ne (255 - $aClearWrap[6])) {
            throw 'The P15 content key cannot be unwrapped.'
        }
        $aCek = [byte[]]$aClearWrap[4..19]
        $aSensitive.Add($aCek)
        $aEncryptedContent = @(Get-DerChildren -Data $aPayload -Parent $aEnvelope[2])
        $aAlgorithm = @(Get-DerChildren -Data $aPayload -Parent $aEncryptedContent[1])
        $aAlgorithmParameters = @(Get-DerChildren -Data $aPayload -Parent $aAlgorithm[1])
        $aContentCipher = @(Get-DerChildren -Data $aPayload -Parent $aAlgorithmParameters[0])
        $aContentIv = [byte[]]$aPayload[$aContentCipher[1].ContentStart..($aContentCipher[1].End - 1)]
        $aEncrypted = [byte[]]$aPayload[$aEncryptedContent[2].ContentStart..($aEncryptedContent[2].End - 1)]
        $aMac = [byte[]]$aPayload[$aEnvelope[3].ContentStart..($aEnvelope[3].End - 1)]
        $aMacKey = Invoke-CryptoPbkdf2 -Algorithm SHA1 -Password $aCek -Salt ([Text.Encoding]::ASCII.GetBytes('authentication')) -Iterations 1 -Length 32
        $aSensitive.Add($aMacKey)
        $oMac = New-Object Security.Cryptography.HMACSHA256
        try {
            $oMac.Key = $aMacKey
            $aExpectedMac = $oMac.ComputeHash([byte[]]($aEncryptedContent[1].Encoded + $aEncrypted))
        } finally { $oMac.Dispose() }
        if (-not (Test-CryptoBytesEqual $aMac $aExpectedMac)) { throw 'The P15 authenticated envelope MAC is invalid.' }
        $aContentKey = Invoke-CryptoPbkdf2 -Algorithm SHA1 -Password $aCek -Salt ([Text.Encoding]::ASCII.GetBytes('encryption')) -Iterations 1 -Length 24
        $aSensitive.Add($aContentKey)
        $aPrivatePadded = & $aDecrypt -Key $aContentKey -Iv $aContentIv -Ciphertext $aEncrypted
        $aSensitive.Add($aPrivatePadded)
        $iPadding = [int]$aPrivatePadded[$aPrivatePadded.Length - 1]
        if ($iPadding -lt 1 -or $iPadding -gt 8) { throw 'Invalid private-key padding.' }
        foreach ($iIndex in (($aPrivatePadded.Length - $iPadding)..($aPrivatePadded.Length - 1))) {
            if ($aPrivatePadded[$iIndex] -ne $iPadding) { throw 'Invalid private-key padding.' }
        }
        $aPrivateDer = [byte[]]$aPrivatePadded[0..($aPrivatePadded.Length - $iPadding - 1)]
        $aSensitive.Add($aPrivateDer)
        $oPrivate = Read-DerElement -Data $aPrivateDer -Offset 0
        if ($oPrivate.Tag -ne 0x30 -or $oPrivate.End -ne $aPrivateDer.Length) { throw 'Invalid private-key DER.' }
        $aPrivateParts = @(Get-DerChildren -Data $aPrivateDer -Parent $oPrivate)
        if ($aPrivateParts.Count -ne 5 -or (($aPrivateParts.Tag -join ',') -ne '131,132,133,134,135')) {
            throw 'Unexpected RSA private-key component tags.'
        }
        $oHash = [Security.Cryptography.SHA256]::Create()
        return ,$oHash.ComputeHash($aPrivateDer)
    } finally {
        if ($oHash) { $oHash.Dispose() }
        foreach ($aData in $aSensitive) { [Array]::Clear($aData, 0, $aData.Length) }
    }
}

if (-not $PSBoundParameters.ContainsKey('KeyPassphrase')) {
    $KeyPassphrase = Read-Host -AsSecureString -Prompt 'Private key password (input is hidden)'
}
$sTempDir = Join-Path ([IO.Path]::GetTempPath()) ('apc-p15-compare-' + [guid]::NewGuid().ToString('N'))
$oCertificate = $null
$oOpenSslProcess = $null
$oReferenceProcess = $null
$sPrivatePem = $null
$sPlainPassword = $null
$aProjectBytes = $null
$aReferenceBytes = $null
try {
    $null = New-Item -ItemType Directory -Path $sTempDir -ErrorAction Stop
    $oIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try { $oUserSid = $oIdentity.User } finally { $oIdentity.Dispose() }
    $oAcl = New-Object System.Security.AccessControl.DirectorySecurity
    $oAcl.SetAccessRuleProtection($true, $false)
    $oRule = New-Object System.Security.AccessControl.FileSystemAccessRule(
        $oUserSid, [Security.AccessControl.FileSystemRights]::FullControl,
        ([Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [Security.AccessControl.InheritanceFlags]::ObjectInherit),
        [Security.AccessControl.PropagationFlags]::None, [Security.AccessControl.AccessControlType]::Allow)
    $oAcl.AddAccessRule($oRule)
    Set-Acl -LiteralPath $sTempDir -AclObject $oAcl -ErrorAction Stop

    $sProjectP15 = Join-Path $sTempDir 'project.p15'
    $sReferenceP15 = Join-Path $sTempDir 'reference.p15'
    $sReferenceKeyP15 = Join-Path $sTempDir 'reference-key.p15'
    $oCertificate = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($sCertificatePath)
    $null = New-ApcP15File -Certificate $oCertificate -PrivateKeyPath $sPrivateKeyPath -KeyPassphrase $KeyPassphrase -Path $sProjectP15 -ErrorAction Stop

    $oOpenSslStart = New-Object System.Diagnostics.ProcessStartInfo
    $oOpenSslStart.FileName = $sOpenSSL
    $oOpenSslStart.Arguments = 'pkey -in "{0}" -traditional -passin stdin' -f $sPrivateKeyPath
    $oOpenSslStart.UseShellExecute = $false
    $oOpenSslStart.CreateNoWindow = $true
    $oOpenSslStart.RedirectStandardInput = $true
    $oOpenSslStart.RedirectStandardOutput = $true
    $oOpenSslStart.RedirectStandardError = $true
    $oOpenSslProcess = [Diagnostics.Process]::Start($oOpenSslStart)
    $pPassword = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($KeyPassphrase)
    try {
        $sPlainPassword = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pPassword)
        $oOpenSslProcess.StandardInput.WriteLine($sPlainPassword)
        $oOpenSslProcess.StandardInput.Close()
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pPassword)
        $sPlainPassword = $null
    }
    $sPrivatePem = $oOpenSslProcess.StandardOutput.ReadToEnd()
    $null = $oOpenSslProcess.StandardError.ReadToEnd()
    $oOpenSslProcess.WaitForExit()
    if ($oOpenSslProcess.ExitCode -ne 0 -or $sPrivatePem -notmatch '^-----BEGIN RSA PRIVATE KEY-----') {
        throw 'OpenSSL could not read the RSA private key. Check the key path and password.'
    }

    $oReferenceStart = New-Object System.Diagnostics.ProcessStartInfo
    $oReferenceStart.FileName = $sReferenceToolPath
    $oReferenceStart.Arguments = 'create --certfile "{0}" --outfile "{1}" --outkeyfile "{2}"' -f $sCertificatePath, $sReferenceP15, $sReferenceKeyP15
    $oReferenceStart.WorkingDirectory = $sTempDir
    $oReferenceStart.UseShellExecute = $false
    $oReferenceStart.CreateNoWindow = $true
    $oReferenceStart.RedirectStandardOutput = $true
    $oReferenceStart.RedirectStandardError = $true
    foreach ($sName in @($oReferenceStart.EnvironmentVariables.Keys)) {
        if ($sName -like 'APC_P15_TOOL*') { $oReferenceStart.EnvironmentVariables.Remove($sName) }
    }
    $oReferenceStart.EnvironmentVariables['APC_P15_TOOL_KEYPEM'] = $sPrivatePem
    $oReferenceProcess = [Diagnostics.Process]::Start($oReferenceStart)
    $null = $oReferenceProcess.StandardOutput.ReadToEnd()
    $null = $oReferenceProcess.StandardError.ReadToEnd()
    $oReferenceProcess.WaitForExit()
    $oReferenceStart.EnvironmentVariables.Remove('APC_P15_TOOL_KEYPEM')
    $sPrivatePem = $null
    if ($oReferenceProcess.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $sReferenceP15 -PathType Leaf)) {
        throw "The independent P15 tool failed (exit code $($oReferenceProcess.ExitCode))."
    }

    $aProjectBytes = [IO.File]::ReadAllBytes($sProjectP15)
    $aReferenceBytes = [IO.File]::ReadAllBytes($sReferenceP15)
    $aProjectRanges = @(Get-TestApcRandomRanges -Data $aProjectBytes)
    $aReferenceRanges = @(Get-TestApcRandomRanges -Data $aReferenceBytes)
    $bComparable = $aProjectBytes.Length -eq $aReferenceBytes.Length -and $aProjectRanges.Count -eq $aReferenceRanges.Count
    for ($iRange = 0; $bComparable -and $iRange -lt $aProjectRanges.Count; $iRange++) {
        if ($aProjectRanges[$iRange].Start -ne $aReferenceRanges[$iRange].Start -or
            $aProjectRanges[$iRange].End -ne $aReferenceRanges[$iRange].End) { $bComparable = $false }
    }
    $aDifferences = [System.Collections.Generic.List[int]]::new()
    if ($bComparable) {
        for ($iOffset = 0; $iOffset -lt $aProjectBytes.Length; $iOffset++) {
            if ($iOffset -ge 220 -and $iOffset -lt 228) { continue }
            $bRandom = $false
            foreach ($oRange in $aProjectRanges) {
                if ($iOffset -ge $oRange.Start -and $iOffset -lt $oRange.End) { $bRandom = $true; break }
            }
            if (-not $bRandom -and $aProjectBytes[$iOffset] -ne $aReferenceBytes[$iOffset]) { $aDifferences.Add($iOffset) }
        }
    }
    Write-Output "Certificate SHA-1: $($oCertificate.Thumbprint)"
    Write-Output "P15 lengths: project=$($aProjectBytes.Length), reference=$($aReferenceBytes.Length)"
    if (-not $bComparable) { throw 'The P15 structures or random-field boundaries differ. Device compatibility is not established.' }
    if ($aDifferences.Count -gt 0) {
        Write-Output "Differing deterministic byte count: $($aDifferences.Count); first offsets: $(@($aDifferences | Select-Object -First 10) -join ', ')"
        throw 'Deterministic P15 bytes differ from the independent reference.'
    }
    Write-Output 'Deterministic P15 fields match the independent reference; random encryption fields and checksums were excluded.'
    $aProjectPrivateDigest = Get-TestApcPrivateKeyDigest -Data $aProjectBytes
    $aReferencePrivateDigest = Get-TestApcPrivateKeyDigest -Data $aReferenceBytes
    try {
        if (-not (Test-CryptoBytesEqual $aProjectPrivateDigest $aReferencePrivateDigest)) {
            throw 'Authenticated P15 private-key components differ from the independent reference.'
        }
    } finally {
        [Array]::Clear($aProjectPrivateDigest, 0, $aProjectPrivateDigest.Length)
        [Array]::Clear($aReferencePrivateDigest, 0, $aReferencePrivateDigest.Length)
    }
    Write-Output 'Both P15 envelopes authenticate and contain identical RSA private-key components.'
    Write-Output 'This offline comparison does not establish that the APC device will accept the certificate.'
} finally {
    if ($oReferenceStart) { $oReferenceStart.EnvironmentVariables.Remove('APC_P15_TOOL_KEYPEM') }
    $sPrivatePem = $null
    $sPlainPassword = $null
    foreach ($aData in @($aProjectBytes, $aReferenceBytes)) { if ($aData -is [byte[]]) { [Array]::Clear($aData, 0, $aData.Length) } }
    if ($oReferenceProcess) { $oReferenceProcess.Dispose() }
    if ($oOpenSslProcess) { $oOpenSslProcess.Dispose() }
    if ($oCertificate) { $oCertificate.Dispose() }
    if (Test-Path -LiteralPath $sTempDir) {
        try { Remove-Item -LiteralPath $sTempDir -Recurse -Force -ErrorAction Stop }
        catch { Write-Warning "Could not remove sensitive temporary files from $sTempDir. Remove them manually." }
    }
}