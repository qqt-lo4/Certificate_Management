function Get-ThisScriptConfig {
    Param(
        [string]$ConfigFilePath = (Join-Path (Get-ScriptDir -InputDir) 'config.json')
    )
    $oConfig = Get-ScriptConfig -ConfigFilePath $ConfigFilePath
    if ($null -eq $oConfig) {
        $oConfig = [PSCustomObject]@{}
    }
    $hDefaults = @{
        CAFilter = ""
        TemplateFilter = ""
        ReportTemplateFilter = ""
        ReportTemplateExcludeFilter = ""
        ReportDaysAhead = 30
        SqlCmsServer = ""
        SqlCertificateTemplate = ""
    }
    foreach ($sProperty in $hDefaults.Keys) {
        if (-not $oConfig.PSObject.Properties[$sProperty]) {
            $oConfig | Add-Member -NotePropertyName $sProperty -NotePropertyValue $hDefaults[$sProperty]
        }
    }
    return $oConfig
}
