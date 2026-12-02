function Edit-JsonConfig {
    <#
    .SYNOPSIS
        Edits a JSON configuration using a schema-based CLI dialog.

    .DESCRIPTION
        Loads an existing JSON object or starts with an empty configuration. Existing
        values prefill the form; missing fields use DefaultValue, then Text, then an
        empty string. Properties outside the schema are preserved. The supplied schema
        is not modified. The file is replaced only after validation and serialization.

    .PARAMETER Properties
        An IDictionary defining fields in display order. Each field is an IDictionary
        supporting DefaultValue and the Read-CLIDialogHashtable options: Text, Regex,
        ValidationScript, ValidationErrorReason, ValueConvertFunction and PasswordChar.
        ValidationScript takes precedence over Regex. Use ValueConvertFunction when
        a JSON value must retain a non-string type.

    .PARAMETER ConfigFilePath
        JSON file to edit. Defaults to config.json in the application's input directory.

    .PARAMETER Header
        Title of the configuration dialog.

    .PARAMETER Config
        Optional reference to the caller's configuration variable, supplied as
        ([ref]$config). Replaces its value with the saved object only after a successful
        file replacement. Cancellation or a save error leaves the variable unchanged.

    .OUTPUTS
        The saved configuration as a PSCustomObject, or null when cancelled.

    .EXAMPLE
        Edit-JsonConfig -ConfigFilePath '.\settings.json' -Properties ([ordered]@{
            Server = @{ DefaultValue = 'localhost'; Regex = '^.+$' }
        })

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0

        1.0.0 - 2026-12-02 - Loïc Ade
            - Added schema-based JSON editing with defaults, validation and typed values
            - Preserve unknown properties and leave the file unchanged on cancellation
            - Display the save confirmation only after successful JSON file replacement
            - Optionally replace the caller's configuration through a reference after saving
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Properties,
        [string]$ConfigFilePath = (Join-Path (Get-ScriptDir -InputDir) 'config.json'),
        [string]$Header = 'Script configuration',
        [ref]$Config
    )

    $oConfig = if (Test-Path -LiteralPath $ConfigFilePath -PathType Leaf) {
        Get-Content -LiteralPath $ConfigFilePath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
    } else {
        [pscustomobject]@{}
    }
    if ($oConfig -isnot [System.Management.Automation.PSCustomObject]) {
        throw 'The configuration file must contain a JSON object.'
    }

    $hFormProperties = [ordered]@{}
    foreach ($sProperty in $Properties.Keys) {
        $oDefinition = $Properties[$sProperty]
        if ($oDefinition -isnot [System.Collections.IDictionary]) {
            throw "The schema for '$sProperty' must be a dictionary."
        }
        $hField = @{}
        foreach ($sOption in $oDefinition.Keys) {
            if ($sOption -ne 'DefaultValue') { $hField[$sOption] = $oDefinition[$sOption] }
        }
        if ($oConfig.PSObject.Properties[$sProperty]) {
            $hField.Text = [string]$oConfig.$sProperty
        } elseif ($oDefinition.Contains('DefaultValue')) {
            $hField.Text = [string]$oDefinition['DefaultValue']
        } elseif (-not $hField.ContainsKey('Text')) {
            $hField.Text = ''
        } else {
            $hField.Text = [string]$hField.Text
        }
        $hFormProperties[$sProperty] = $hField
    }

    $oResult = Read-CLIDialogHashtable -Properties $hFormProperties -Header $Header -AllowCancel
    if ($null -eq $oResult) { return $null }
    if ($oResult -isnot [System.Collections.IDictionary]) {
        throw 'The configuration dialog must return a dictionary of validated values.'
    }
    foreach ($sProperty in $Properties.Keys) {
        if (-not $oResult.Contains($sProperty)) {
            throw "The configuration dialog did not return '$sProperty'."
        }
        $oConfig | Add-Member -NotePropertyName $sProperty -NotePropertyValue $oResult[$sProperty] -Force
    }

    $sJson = $oConfig | ConvertTo-Json -Depth 100 -ErrorAction Stop
    $sDirectory = Split-Path -Path ([System.IO.Path]::GetFullPath($ConfigFilePath)) -Parent
    $null = New-Item -Path $sDirectory -ItemType Directory -Force -ErrorAction Stop
    $sTempPath = Join-Path $sDirectory ([System.IO.Path]::GetRandomFileName())
    try {
        $sJson | Set-Content -LiteralPath $sTempPath -Encoding UTF8 -ErrorAction Stop
        Move-Item -LiteralPath $sTempPath -Destination $ConfigFilePath -Force -ErrorAction Stop
    } finally {
        if (Test-Path -LiteralPath $sTempPath) {
            Remove-Item -LiteralPath $sTempPath -Force -ErrorAction SilentlyContinue
        }
    }
    if ($null -ne $Config) { $Config.Value = $oConfig }
    Write-Host "Configuration saved." -ForegroundColor Green
    Write-Host ""
    return $oConfig
}