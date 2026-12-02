function Select-CertFolder {
    Param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Message,
        [switch]$AllowBack
    )
    $sWorkingDir = (Get-ScriptDir -WorkingDir)
    $oFolder = Select-CLIFileFromFolder -Path $sWorkingDir -Filter "*" -ColumnName "Name" -SeparatorColor Blue -SelectHeaderMessage $Message -AllowBack:$AllowBack
    if ($oFolder.PSTypeNames -and $oFolder.PSTypeNames[0] -like "DialogResult.Action.*") {
        return $oFolder
    }
    return $oFolder.Value.FullName
}
