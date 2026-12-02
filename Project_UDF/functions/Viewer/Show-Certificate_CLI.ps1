function Show-Certificate_CLI {
    # View a certificate: choose a working folder, then a certificate file of that folder.
    # "Other source" accepts any file path, an HTTPS URL or a host[:port].
    # Returns a DialogResult.Action.Exit when the user chose Exit, nothing on Back.
    Param(
        [string]$OpenSSLPath
    )
    $cSep = [System.ConsoleColor]::Blue
    $sWorkingDir = (Get-ScriptDir -WorkingDir).TrimEnd("\")

    while ($true) {
        # 1. Folders holding certificate files (and the working folder itself when it holds some)
        $aFolders = @()
        $aRootFiles = @(Get-CertificateFileInFolder -Path $sWorkingDir)
        if ($aRootFiles.Count -gt 0) {
            $aFolders += [pscustomobject]@{ Name = "(working folder)"; Files = $aRootFiles.Count; Path = $sWorkingDir; Recurse = $false }
        }
        foreach ($oDir in (Get-ChildItem -LiteralPath $sWorkingDir -Directory -ErrorAction SilentlyContinue | Sort-Object -Property Name)) {
            $iCount = @(Get-CertificateFileInFolder -Path $oDir.FullName -Recurse).Count
            if ($iCount -gt 0) {
                $aFolders += [pscustomobject]@{ Name = $oDir.Name; Files = $iCount; Path = $oDir.FullName; Recurse = $true }
            }
        }
        $oFolderSel = Select-CLIDialogObjectInArray -Objects $aFolders `
            -SelectedColumns @(@{ l = "Name"; e = { $_.Name } }, @{ l = "Files"; e = { $_.Files } }) `
            -SelectHeaderMessage "Which certificate do you want to view?" `
            -EmptyArrayMessage "No certificate file in the working folders - use 'Other source'" `
            -OtherMenuItems @(
                New-CLIDialogButton -Other -Text "&Other source" -Object { return "Other" }
                New-CLIDialogButton -Text "&Back" -Back
                New-CLIDialogButton -Text "&Exit" -Exit
            ) `
            -FooterMessage "" -SeparatorColor $cSep -HeaderTextInSeparator -Space -DontShowPageNumberWhenOnlyOnePage
        if (Test-DialogAction $oFolderSel -Action "Exit") { return $oFolderSel }

        if (Test-DialogAction $oFolderSel -Action "Other") {
            $oInput = Read-CLIDialogValidatedValue `
                -Header "Enter a certificate file path, an HTTPS or RDP URL, a host[:port], or a SQL Server instance (server\instance)" `
                -PropertyName "Path / URL / Host" `
                -ValidationMethod { param($v) return ($v.Trim().Length -gt 0) } `
                -ErrorMessage "Value cannot be empty" `
                -AllowBack
            if (Test-DialogAction $oInput) { continue }
            $sSource = if ($oInput.PSTypeNames -and $oInput.PSTypeNames[0] -eq "DialogResult.Value") { $oInput.Value } else { [string]$oInput }
            $oResult = Show-CertificateSource_CLI -Source $sSource -OpenSSLPath $OpenSSLPath
            if (Test-DialogAction $oResult -Action "Exit") { return $oResult }
            continue
        }
        if (Test-DialogAction $oFolderSel) { return }
        $oFolder = $oFolderSel.Value

        # 2. Certificate files of the folder (opened directly when there is only one)
        while ($true) {
            $aFiles = @(Get-CertificateFileInFolder -Path $oFolder.Path -Recurse:$oFolder.Recurse | Sort-Object -Property FullName | ForEach-Object {
                [pscustomobject]@{
                    File     = $_.FullName.Substring($oFolder.Path.TrimEnd("\").Length + 1)
                    Modified = $_.LastWriteTime.ToString("yyyy-MM-dd HH:mm")
                    FullName = $_.FullName
                }
            })
            if ($aFiles.Count -eq 0) { break }
            $sFile = if ($aFiles.Count -eq 1) {
                $aFiles[0].FullName
            } else {
                $oFileSel = Select-CLIDialogObjectInArray -Objects $aFiles `
                    -SelectedColumns @(@{ l = "File"; e = { $_.File } }, @{ l = "Modified"; e = { $_.Modified } }) `
                    -SelectHeaderMessage "Certificate files in $($oFolder.Name)" `
                    -OtherMenuItems @(
                        New-CLIDialogButton -Text "&Back" -Back
                        New-CLIDialogButton -Text "&Exit" -Exit
                    ) `
                    -FooterMessage "" -SeparatorColor $cSep -HeaderTextInSeparator -Space -DontShowPageNumberWhenOnlyOnePage
                if (Test-DialogAction $oFileSel -Action "Exit") { return $oFileSel }
                if (Test-DialogAction $oFileSel) { break }
                $oFileSel.Value.FullName
            }
            $oResult = Show-CertificateSource_CLI -Source $sFile -OpenSSLPath $OpenSSLPath
            if (Test-DialogAction $oResult -Action "Exit") { return $oResult }
            if ($aFiles.Count -eq 1) { break }
        }
    }
}
