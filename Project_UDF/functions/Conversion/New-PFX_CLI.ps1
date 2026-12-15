function New-PFX_CLI {
    [CmdletBinding()]
    Param(
        [string]$OpenSSLPath,
        [securestring]$PrivateKeyPassword,
        [string]$CertFolder,
        [switch]$ForWindowsStore
    )
    $sCertFolder = if ($CertFolder) {
        $CertFolder
    } else {
        Select-CertFolder -Message "For which certificate do you want to build a PFX?" -AllowBack
    }
    if ($sCertFolder.PSTypeNames -and $sCertFolder.PSTypeNames[0] -like "DialogResult.Action.*") { return }
    $oCertInfo = Get-CertInfo -CertFolder $sCertFolder
    # File base name must be file-system safe: prefer the stored SafeName, fall back to a
    # sanitized FriendlyName (older CertInfo), then to the folder-derived name.
    $sCertName = if ($oCertInfo -and $oCertInfo.MoreInfo.SafeName) {
        $oCertInfo.MoreInfo.SafeName
    } elseif ($oCertInfo -and $oCertInfo.MoreInfo.FriendlyName) {
        ConvertTo-SafeFileName -Name $oCertInfo.MoreInfo.FriendlyName
    } else {
        $sCertFolderName = $sCertFolder.Substring($sCertFolder.LastIndexOf("\") + 1)
        Get-CertificateNameFromFolder -FolderName $sCertFolderName
    }
    $sKeyFile = $sCertFolder + "\" + $sCertName + ".key"
    if (-not (Test-Path $sKeyFile -PathType Leaf)) {
        Write-Error "Private key file not found: $sKeyFile"
        return
    }
    $sOutPFXFile = $sCertFolder + "\" + $sCertName + ".pfx"

    # Three-tier detection:
    #   1. canonical PKI bundle <name>.p7b — sufficient on its own
    #   2. otherwise scan the folder for any .cer/.crt files
    #   3. otherwise ask the user for the cert files via a multi-line prompt
    $sP7BFile = "$sCertFolder\$sCertName.p7b"
    $aCertFiles = if (Test-Path -LiteralPath $sP7BFile -PathType Leaf) {
        Write-Host "Using PKI bundle: $sP7BFile" -ForegroundColor Cyan
        @($sP7BFile)
    } else {
        $aFolderCertFiles = @(Get-ChildItem -Path "$sCertFolder\*" -Include "*.cer", "*.crt" -File |
            Where-Object { $_.Name -notlike "*.p7b.cer" } |
            ForEach-Object { $_.FullName })
        if ($aFolderCertFiles.Count -gt 0) {
            Write-Host "Using certificate files found in $sCertFolder :" -ForegroundColor Cyan
            foreach ($f in $aFolderCertFiles) { Write-Host "  $f" }
            $aFolderCertFiles
        } else {
            Write-Host "No certificate files found in $sCertFolder." -ForegroundColor Yellow
            $oArr = Read-CLIDialogArray `
                -Header "Certificate files for PFX generation" `
                -TextBoxHeader "Path" `
                -HintMessage "Enter one path per line. CER/CRT/P7B accepted, in any order. Surrounding quotes are stripped." `
                -VisibleLines 6 `
                -ValidationScript {
                    param($line)
                    $p = $line.Trim().Trim('"').Trim("'")
                    return ($p.Length -gt 0 -and (Test-Path -LiteralPath $p -PathType Leaf))
                } `
                -AllowCancel
            if ($null -eq $oArr -or ($oArr.PSTypeNames -and $oArr.PSTypeNames[0] -like "DialogResult.Action.*")) { return }
            @($oArr | ForEach-Object { $_.Trim().Trim('"').Trim("'") } | Where-Object { $_.Length -gt 0 })
        }
    }

    if ($aCertFiles.Count -eq 0) {
        Write-Host "No certificate files provided. Aborting." -ForegroundColor Red
        return
    }

    $ssKeyPassword = if ($PrivateKeyPassword) {
        $PrivateKeyPassword
    } else {
        Read-Host -AsSecureString -Prompt "Please enter private key password"
    }
    $sWindowsPFX = if ($ForWindowsStore) {
        "Yes"
    } else {
        Invoke-YesNoCLIDialog -YN -Message "Will this PFX be used in the Windows certificate store?"
    }

    $hMergeOptions = @{
        PrivateKey       = $sKeyFile
        CertificateFiles = $aCertFiles
        IncludeOSStore   = $true
        OutPFXFile       = $sOutPFXFile
        OpenSSLPath      = $OpenSSLPath
        PFXPassword      = $ssKeyPassword
        KeyPassword      = $ssKeyPassword
        FriendlyName     = if ($oCertInfo -and $oCertInfo.MoreInfo.FriendlyName) { $oCertInfo.MoreInfo.FriendlyName } else { $sCertName }
        WindowsPFX       = ($sWindowsPFX -eq "Yes")
    }

    try {
        Merge-OpenSSLPFX @hMergeOptions
    } catch {
        if ("$_" -notmatch 'Chain is missing the root') {
            Write-Host "PFX generation failed: $_" -ForegroundColor Red
            return
        }
        Write-Host "$_" -ForegroundColor Yellow
        $sWithoutRoot = Invoke-YesNoCLIDialog -YN -Vertical -Recommended No `
            -Message "The root certificate was not found in the folder nor in the Windows stores. Build the PFX without the root?" `
            -YesButtonText "&Yes, without the root" -NoButtonText "&No, cancel (add the root file to the folder and retry)"
        if ($sWithoutRoot -ne "Yes") { return }
        try {
            Merge-OpenSSLPFX @hMergeOptions -AllowMissingRoot
        } catch {
            Write-Host "PFX generation failed: $_" -ForegroundColor Red
            return
        }
    }

    if (Test-Path $sOutPFXFile) {
        Write-Host "PFX generated successfully:" -ForegroundColor Green
        Write-Host $sOutPFXFile
        Write-Host ""
        return [pscustomobject]@{
            PfxPath           = $sOutPFXFile
            Password          = $ssKeyPassword
            Folder            = $sCertFolder
            PrivateKeyPath    = $sKeyFile
            PrivateKeyPassword = $ssKeyPassword
        }
    } else {
        Write-Host "PFX generation failed" -ForegroundColor Red
        Write-Host ""
    }
}
