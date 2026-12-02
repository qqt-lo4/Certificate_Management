function Get-NameshieldSession_CLI {
    # Returns a Nameshield session; the token is kept per environment for this PowerShell session
    Param(
        [ValidateSet('OTE', 'Production')]
        [string]$Environment
    )
    $sEnvironment = $Environment
    if (-not $sEnvironment) {
        $aEnvironments = @(
            [PSCustomObject]@{ Id = 'OTE'; Text = 'OTE (test environment)' }
            [PSCustomObject]@{ Id = 'Production'; Text = 'Production (orders may be invoiced)' }
        )
        $oSelection = Select-CLIDialogObjectInArray -Objects $aEnvironments `
            -SelectedColumns @{ l = 'Environment'; e = { $_.Text } } -SelectHeaderMessage 'Nameshield environment' `
            -OtherMenuItems @(New-CLIDialogButton -Text '&Back' -Back) `
            -FooterMessage '' -SeparatorColor Blue -HeaderTextInSeparator -Space -DontShowPageNumberWhenOnlyOnePage
        if (Test-DialogAction $oSelection) { return }
        $sEnvironment = $oSelection.Value.Id
    }
    if (-not $Global:NameshieldSessions) { $Global:NameshieldSessions = @{} }
    if (-not $Global:NameshieldSessions.ContainsKey($sEnvironment)) {
        $ssToken = Read-Host -AsSecureString -Prompt "Nameshield $sEnvironment API token"
        if ($ssToken.Length -eq 0) { return }
        $oSession = New-NameshieldSession -Token $ssToken -Environment $sEnvironment
        try {
            $null = Invoke-NameshieldApi -Session $oSession -Path 'ssl/v2/products' -Query @{ 'page[size]' = 1 }
        } catch {
            Write-Host "Nameshield $sEnvironment connection failed: $_" -ForegroundColor Red
            return
        }
        $Global:NameshieldSessions[$sEnvironment] = $oSession
    }
    return $Global:NameshieldSessions[$sEnvironment]
}
