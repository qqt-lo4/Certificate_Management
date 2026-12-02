function Get-ScriptConfig {
    <#
    .SYNOPSIS
        Loads configuration from a JSON file with fallback search locations

    .DESCRIPTION
        Locates a JSON config file using Get-RootScriptConfigFile and returns its contents
        as a PSObject or hashtable. An optional schema supplies defaults for missing
        properties without replacing existing values or removing unknown properties.

    .PARAMETER ConfigFileName
        Name of the config file (default: "config.json").

    .PARAMETER ToHashtable
        Return as hashtable instead of PSObject.

    .PARAMETER ConfigFilePath
        Direct path to a config file. Supports variables resolved by Resolve-PathWithVariables.
        If provided and non-empty, skips the folder search entirely.

    .PARAMETER ScriptRoot
        Search in the script root directory.

    .PARAMETER InputDir
        Search in the input directory resolved by Get-ScriptDir -InputDir.

    .PARAMETER AppData
        Search in the user's AppData directory.

    .PARAMETER ProgramData
        Search in the ProgramData directory.

    .PARAMETER Properties
        Optional IDictionary schema. Each field is an IDictionary whose DefaultValue
        is added only when the JSON property is absent. Existing null, empty, zero or
        false values are preserved. Fields without DefaultValue are not added.
        Validation and conversion options in the schema are reserved for editing;
        loading does not validate or convert existing values.

    .OUTPUTS
        [PSObject] or [Hashtable]. Configuration data, or $null if not found and no
        schema was supplied. With a schema, missing files return default configuration
        without creating a file. Schema-based configuration must be a JSON object.

    .EXAMPLE
        $config = Get-ScriptConfig

    .EXAMPLE
        $config = Get-ScriptConfig -ConfigFileName "settings.json" -AppData -ToHashtable

    .EXAMPLE
        $config = Get-ScriptConfig -ConfigFilePath "%PSScriptRoot%\myconfig.json"

    .NOTES
        Author  : Loïc Ade
        Version : 2.1.0

        1.0.0 - Initial version. Config file search in ScriptRoot, AppData, ProgramData.
        1.1.0 (2026-03-03) - Added -ConfigFilePath parameter with Resolve-PathWithVariables support.
                           - Added -PathOnly parameter to return the resolved file path only.
        1.2.0 (2026-03-09) - Added -InputDir parameter to search in Get-ScriptDir -InputDir location.
                           - Removed -DevConfigFolderName parameter (replaced by -InputDir).
        1.3.0 (2026-03-10) - Uses Get-RootScriptInfo instead of Get-RootScriptName and Get-RootScriptPath.
        2.0.0 (2026-03-14) - Delegates file search to Get-RootScriptConfigFile.
                           - Removed -PathOnly parameter (use Get-RootScriptConfigFile directly).
        2.1.0 (2026-12-02) - Added an optional Properties schema for missing-field defaults.
                   - Preserve existing and unknown values; support missing files and ToHashtable.
    #>

    Param(
        [string]$ConfigFileName = "config.json",
        [switch]$ToHashtable,
        [AllowNull()]
        [string]$ConfigFilePath,
        [switch]$ScriptRoot,
        [switch]$InputDir,
        [switch]$AppData,
        [switch]$ProgramData,
        [System.Collections.IDictionary]$Properties
    )
    Process {
        $params = @{ ConfigFileName = $ConfigFileName }
        if ($ConfigFilePath) { $params.ConfigFilePath = $ConfigFilePath }
        if ($ScriptRoot) { $params.ScriptRoot = $true }
        if ($InputDir) { $params.InputDir = $true }
        if ($AppData) { $params.AppData = $true }
        if ($ProgramData) { $params.ProgramData = $true }

        $sConfigFilePath = Get-RootScriptConfigFile @params

        if ($sConfigFilePath -ne "" -and (Test-Path -Path $sConfigFilePath -PathType Leaf)) {
            $oResult = Get-Content -Path $sConfigFilePath | ConvertFrom-Json
        } else {
            $oResult = $null
        }
        if ($null -ne $Properties) {
            if ($null -eq $oResult) {
                $oResult = [PSCustomObject]@{}
            }
            if ($oResult -isnot [System.Management.Automation.PSCustomObject]) {
                throw 'Schema-based configuration must be a JSON object.'
            }
            foreach ($sProperty in $Properties.Keys) {
                $oDefinition = $Properties[$sProperty]
                if ($oDefinition -isnot [System.Collections.IDictionary]) {
                    throw "The schema for '$sProperty' must be a dictionary."
                }
                if (-not $oResult.PSObject.Properties[$sProperty] -and $oDefinition.Contains('DefaultValue')) {
                    $oResult | Add-Member -NotePropertyName $sProperty -NotePropertyValue $oDefinition['DefaultValue']
                }
            }
        }
        if ($null -ne $oResult -and $ToHashtable) {
            $oResult = $oResult | ConvertTo-Hashtable
        }
        return $oResult
    }
}
