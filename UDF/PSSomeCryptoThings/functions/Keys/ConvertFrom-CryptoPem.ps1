function ConvertFrom-CryptoPem {
    <#
    .SYNOPSIS
        Extracts the first PEM block of a text: label, headers and DER bytes.

    .PARAMETER Text
        PEM text ("-----BEGIN ...-----").

    .OUTPUTS
        PSCustomObject: Label, Headers (hashtable), Data (bytes).

    .EXAMPLE
        ConvertFrom-CryptoPem (Get-Content key.pem -Raw)

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Text
    )
    $oMatch = [regex]::Match($Text, '-----BEGIN ([A-Z0-9 ]+)-----\r?\n(.*?)-----END \1-----', [System.Text.RegularExpressions.RegexOptions]::Singleline)
    if (-not $oMatch.Success) { throw "No PEM block found." }
    $hHeaders = @{}
    $aBody = New-Object System.Collections.Generic.List[string]
    foreach ($sLine in ($oMatch.Groups[2].Value -split "\r?\n")) {
        if ($sLine -match '^([A-Za-z\-]+):\s*(.*)$') { $hHeaders[$Matches[1]] = $Matches[2].Trim() }
        elseif ($sLine.Trim()) { $aBody.Add($sLine.Trim()) }
    }
    return [pscustomobject]@{
        Label   = $oMatch.Groups[1].Value
        Headers = $hHeaders
        Data    = [Convert]::FromBase64String(($aBody -join ""))
    }
}
