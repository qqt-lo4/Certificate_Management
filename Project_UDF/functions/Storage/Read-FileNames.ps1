function Read-FileNames {
    Param(
        [string]$DefaultFriendlyName,
        [switch]$AllowBack,
        [string]$FriendlyName   # when set, no dialog: this name is used directly
    )
    $sFriendlyName = if ($FriendlyName) {
        $FriendlyName
    } else {
        $oFriendlyName = Read-CLIDialogFilePath `
            -Header "Please enter a friendly name. It will be used to generate certificate files and used in the pfx." `
            -PropertyName "Friendly name" -AllowNonExisting -AllowBack:$AllowBack `
            -DefaultValue $DefaultFriendlyName -ErrorMessage "Friendly name cannot be empty"
        if ($null -ne $oFriendlyName -and $oFriendlyName.PSTypeNames -and $oFriendlyName.PSTypeNames[0] -eq "DialogResult.Action.Back") {
            return $oFriendlyName
        }
        $oFriendlyName
    }
    # The friendly name can legitimately contain characters that are illegal in Windows paths
    # (e.g. a wildcard "*.example.com"). Keep $sFriendlyName as-is for the PFX friendly name, but
    # derive a file-system-safe name for the working folder and the generated file names.
    $sSafeName = ConvertTo-SafeFileName -Name $sFriendlyName
    $sWorkingDir = Get-ScriptDir -WorkingDir
    $sRealFolderName = $sSafeName
    $sFinalFolderName = $sWorkingDir + "\" + $sSafeName
    if (Test-Path ($sFinalFolderName)) {
        $sRealFolderName = $sSafeName + "_" + (Get-Date -Format "yyyyMMdd-HHmmss")
        $sFinalFolderName = $sWorkingDir + "\" + $sRealFolderName
    }
    New-Item -Path $sFinalFolderName -ItemType Directory | Out-Null
    $sKeyFileName = $sFinalFolderName + "\" + $sSafeName + ".key"
    $sCSRFileName = $sFinalFolderName + "\" + $sSafeName + ".req"
    $sConfigFileName = $sFinalFolderName + "\" + $sSafeName + ".inf"
    $hResult = @{
        SettingsInfPath = $sConfigFileName
        KeyOutPath = $sKeyFileName
        CSROutPath = $sCSRFileName
        FriendlyName = $sFriendlyName
        SafeName = $sSafeName
        FolderName = $sRealFolderName
    }
    return $hResult
}
