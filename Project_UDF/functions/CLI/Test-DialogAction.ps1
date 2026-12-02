function Test-DialogAction {
    # True when $Result is a dialog action (Back, Exit...) or nothing; -Action narrows to one action
    Param(
        [object]$Result,
        [string]$Action = "*"
    )
    if ($null -eq $Result) { return ($Action -eq "*") }
    return [bool]($Result.PSTypeNames -and $Result.PSTypeNames[0] -like "DialogResult.Action.$Action")
}
