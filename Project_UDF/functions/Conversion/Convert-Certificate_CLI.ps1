function Convert-Certificate_CLI {
    Param(
        [string]$OpenSSLPath
    )

    function Remove-FileSecure {
        Param([string]$Path)
        if (Test-Path -LiteralPath $Path -PathType Leaf) {
            try {
                $len = (Get-Item -LiteralPath $Path).Length
                if ($len -gt 0) { [System.IO.File]::WriteAllBytes($Path, (New-Object byte[] $len)) }
            } catch {}
            Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
        }
    }

    # 1. Select the source PFX: every *.pfx found in the working folders, plus a "Select
    #    Another File" option (AllowOtherFile) to pick an external PFX. An external file is
    #    copied into a new working subfolder named "<pfx>_<date>", which then becomes the
    #    working folder for the rest of the flow; a file already in the working tree is used
    #    in place (its own folder is the working folder).
    $sWorkingDir = Get-ScriptDir -WorkingDir
    $oSel = Select-CLIFileFromFolder -Path $sWorkingDir -Filter "*.pfx" -Recurse -ColumnName "Folder" -AllowOtherFile -AllowBack `
        -SelectHeaderMessage "Select the PFX to convert (or choose another file)" `
        -OtherFilePromptText "Enter the path to the PFX file to convert" `
        -EmptyArrayMessage "No PFX found in the working folders - use 'Select Another File'" `
        -SeparatorColor Blue
    if (-not $oSel -or ($oSel.PSTypeNames -and $oSel.PSTypeNames[0] -eq "DialogResult.Action.Back")) { return }
    $oFile = $oSel.Value
    if (-not $oFile) { return }

    $bExternal = ($oSel.PSTypeNames -and $oSel.PSTypeNames[0] -eq "DialogResult.Action.Other")
    if ($bExternal) {
        $sName = [System.IO.Path]::GetFileNameWithoutExtension($oFile.FullName)
        $sCertFolder = Join-Path $sWorkingDir ($sName + "_" + (Get-Date -Format "yyyyMMdd-HHmmss"))
        New-Item -Path $sCertFolder -ItemType Directory -Force | Out-Null
        $sPfxPath = Join-Path $sCertFolder $oFile.Name
        Copy-Item -LiteralPath $oFile.FullName -Destination $sPfxPath -Force
        Write-Host "Copied PFX to working folder: $sCertFolder" -ForegroundColor Cyan
    } else {
        $sPfxPath = $oFile.FullName
        $sCertFolder = $oFile.Directory.FullName
    }

    # 2. Read the source PFX password (validated by actually opening the PFX)
    $ssSrcPwd = $null
    while ($true) {
        $ssSrcPwd = Read-Host -AsSecureString -Prompt "Source PFX password (leave empty if none)"
        $sPlain = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto(
            [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($ssSrcPwd))
        try {
            $oTest = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2(
                $sPfxPath, $sPlain, [System.Security.Cryptography.X509Certificates.X509KeyStorageFlags]::Exportable)
            if ($oTest) { break }
        } catch {
            Write-Host "Cannot open the PFX with this password. Please try again." -ForegroundColor Red
        }
    }

    # 3. Conversion options form
    $oOpt = Read-PFXConversionOptions -AllowBack
    if ($null -eq $oOpt) { return }
    if ($oOpt.PSTypeNames -and $oOpt.PSTypeNames[0] -like "DialogResult.Action.*") { return }

    # 4. Normalize per container
    $sContainer = $oOpt.Container
    $bIsPem = ($sContainer -eq "PEMCombined" -or $sContainer -eq "PEMSeparate")
    $bIncludeKey = if ($sContainer -eq "DER") { $false } elseif ($sContainer -eq "PFX") { $true } else { $oOpt.IncludeKey }
    $bEncrypt = ($oOpt.Protection -eq "Encrypt")

    # 5. Output passwords (only when encryption is requested and meaningful)
    $ssOutKeyPwd = $null
    $ssOutPfxPwd = $null
    if ($sContainer -eq "PFX" -and $bEncrypt) {
        $ssOutPfxPwd = Read-CLIDialogNewPassword -Header "Output PFX password" -ErrorNotMatching "Passwords are not the same, please try again"
        if ($null -eq $ssOutPfxPwd) { return }
    } elseif ($bIsPem -and $bIncludeKey -and $bEncrypt) {
        $ssOutKeyPwd = Read-CLIDialogNewPassword -Header "Private key password" -ErrorNotMatching "Passwords are not the same, please try again"
        if ($null -eq $ssOutKeyPwd) { return }
    }

    # 6. Output folder + base name
    $sStamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $sBaseName = [System.IO.Path]::GetFileNameWithoutExtension($sPfxPath)
    $sOutDir = Join-Path $sCertFolder ("export_" + $sStamp)
    New-Item -Path $sOutDir -ItemType Directory | Out-Null

    # 7. Run the conversion engine
    $hConv = @{
        PfxPath     = $sPfxPath
        PfxPassword = $ssSrcPwd
        OutputDir   = $sOutDir
        BaseName    = $sBaseName
        Container   = $sContainer
        OpenSSLPath = $OpenSSLPath
    }
    if ($oOpt.IncludeChain) { $hConv.IncludeChain = $true }
    if ($oOpt.IncludeRoot)  { $hConv.IncludeRoot = $true }
    if ($bIncludeKey)       { $hConv.IncludeKey = $true }
    if ($bIsPem) {
        $hConv.KeyFormat = $oOpt.KeyFormat
        $hConv.KeyEncryption = if ($bEncrypt) { "Encrypt" } else { "Plain" }
        if ($ssOutKeyPwd) { $hConv.OutKeyPassword = $ssOutKeyPwd }
    }
    if ($sContainer -eq "PFX" -and $ssOutPfxPwd) { $hConv.OutPfxPassword = $ssOutPfxPwd }

    $oResult = try {
        Convert-CertificateFormat @hConv
    } catch {
        Write-Host "Conversion failed: $_" -ForegroundColor Red
        Remove-Item -LiteralPath $sOutDir -Recurse -Force -ErrorAction SilentlyContinue
        return
    }

    # 8. When a private key is in clear, wrap everything in a password-protected ZIP
    if ($oResult.KeyInClear) {
        Write-Host "The output holds an unencrypted private key; it will be stored in a password-protected ZIP." -ForegroundColor Yellow
        # 7-Zip's command line cannot carry a double-quote in the password, so reject it here.
        $ssZipPwd = $null
        while ($true) {
            $ssZipPwd = Read-CLIDialogNewPassword -Header "ZIP password (the double-quote character is not supported)" -ErrorNotMatching "Passwords are not the same, please try again"
            if ($null -eq $ssZipPwd) {
                Write-Host "No ZIP password provided. Aborting and cleaning up." -ForegroundColor Red
                foreach ($f in $oResult.Files) { Remove-FileSecure -Path $f }
                Remove-Item -LiteralPath $sOutDir -Recurse -Force -ErrorAction SilentlyContinue
                return
            }
            $sZipChk = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto(
                [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($ssZipPwd))
            if ($sZipChk.Contains('"')) {
                Write-Host "The ZIP password cannot contain a double-quote (`") character; 7-Zip cannot carry it. Please choose another." -ForegroundColor Yellow
                continue
            }
            break
        }
        $sAnswer = Invoke-YesNoCLIDialog -YN -Vertical -Message "ZIP encryption method?" `
            -YesButtonText "AES-256 (security - needs 7-Zip / WinZip to open)" `
            -NoButtonText "ZipCrypto (compatibility - opens in Windows Explorer, weaker)"
        $sMethod = if ($sAnswer -eq "Yes") { "AES256" } else { "ZipCrypto" }

        $sZip = Join-Path $sCertFolder ("export_" + $sStamp + ".zip")
        try {
            New-7ZipArchive -Content $oResult.Files -OutputArchivePath $sZip -ArchiveType zip -Password $ssZipPwd -ZipEncryptionMethod $sMethod
        } catch {
            Write-Host "ZIP creation failed: $_" -ForegroundColor Red
            return
        }
        # Remove the plaintext output so only the encrypted ZIP remains in the target folder
        foreach ($f in $oResult.Files) { Remove-FileSecure -Path $f }
        Remove-Item -LiteralPath $sOutDir -Recurse -Force -ErrorAction SilentlyContinue

        if (Test-Path -LiteralPath $sZip) {
            Write-Host "Password-protected ZIP created ($sMethod):" -ForegroundColor Green
            Write-Host "  $sZip"
        } else {
            Write-Host "ZIP creation failed." -ForegroundColor Red
        }
    } else {
        Write-Host "Conversion done. Files created in:" -ForegroundColor Green
        Write-Host "  $sOutDir"
        foreach ($f in $oResult.Files) { Write-Host ("    " + (Split-Path $f -Leaf)) }
    }
    Write-Host ""
}
