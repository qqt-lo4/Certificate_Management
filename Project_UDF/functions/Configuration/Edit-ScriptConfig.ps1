function Edit-ScriptConfig {
    <#
    .SYNOPSIS
        Edits the certificate project's configuration using the generic JSON editor.

    .PARAMETER ConfigFilePath
        Configuration file, defaulting to config.json in the application's input directory.

    .PARAMETER Config
        Required reference to the caller's configuration variable, supplied as
        ([ref]$ScriptConfig). Edit-JsonConfig replaces its value after a successful save.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0

        1.0.0 - 2026-12-02 - Loïc Ade
            - Delegate JSON editing to Edit-JsonConfig with the project's validation schema
            - Pass the configuration reference to Edit-JsonConfig for replacement after saving
            - Delegate the save confirmation to Edit-JsonConfig
    #>
    Param(
        [string]$ConfigFilePath = (Join-Path (Get-ScriptDir -InputDir) 'config.json'),
        [Parameter(Mandatory)]
        [ref]$Config
    )
    $sRegexValidation = {
        param($value)
        try {
            $null = [regex]::new([string]$value)
            return $true
        } catch {
            return $false
        }
    }
    $hProperties = [ordered]@{
        "CAFilter" = @{ DefaultValue = $Config.Value.CAFilter; ValidationScript = $sRegexValidation; ValidationErrorReason = 'Invalid regular expression.' }
        "TemplateFilter" = @{ DefaultValue = $Config.Value.TemplateFilter; ValidationScript = $sRegexValidation; ValidationErrorReason = 'Invalid regular expression.' }
        "ReportTemplateFilter" = @{ DefaultValue = $Config.Value.ReportTemplateFilter; ValidationScript = $sRegexValidation; ValidationErrorReason = 'Invalid regular expression.' }
        "ReportTemplateExcludeFilter" = @{ DefaultValue = $Config.Value.ReportTemplateExcludeFilter; ValidationScript = $sRegexValidation; ValidationErrorReason = 'Invalid regular expression.' }
        "SqlCmsServer" = @{ DefaultValue = $Config.Value.SqlCmsServer }
        "SqlCertificateTemplate" = @{ DefaultValue = $Config.Value.SqlCertificateTemplate }
        "ReportDaysAhead" = @{
            DefaultValue = $Config.Value.ReportDaysAhead
            ValidationScript = {
                param($value)
                $iDaysAhead = 0
                return ([int]::TryParse([string]$value, [ref]$iDaysAhead) -and $iDaysAhead -gt 0)
            }
            ValidationErrorReason = 'ReportDaysAhead must be a positive number.'
            ValueConvertFunction = { param($value) [int]$value }
        }
    }
    $null = Edit-JsonConfig -Properties $hProperties -ConfigFilePath $ConfigFilePath -Header "Script configuration" -Config $Config
}
