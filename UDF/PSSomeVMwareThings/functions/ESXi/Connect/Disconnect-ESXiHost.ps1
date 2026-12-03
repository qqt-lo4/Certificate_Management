function Disconnect-ESXiHost {
    <#
    .SYNOPSIS
        Closes the session on a standalone ESXi host.

    .DESCRIPTION
        Logs out so the session stops counting against the host rather than waiting
        for its idle timeout. A host has a limited number of sessions, and a script
        that runs every night would otherwise leave one behind each time.

    .PARAMETER Connection
        The connection to close. Defaults to $Global:ESXiAPI.

    .EXAMPLE
        Disconnect-ESXiHost -Connection $oHost

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0

        History :
            1.0.0 - 2026-09-28 - Initial version
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Position = 0)]
        [object]$Connection
    )

    $oConnection = if ($Connection) { $Connection } else { $Global:ESXiAPI }
    if ($null -eq $oConnection) { return }

    try {
        $null = $oConnection.CallSOAP(@"
    <Logout xmlns="urn:vim25">
      <_this type="SessionManager">$([System.Security.SecurityElement]::Escape($oConnection.SessionManager))</_this>
    </Logout>
"@, $false)
    } catch {
        # An expired session is the usual reason, and there is nothing left to close.
        Write-Verbose "Logout from $($oConnection.Address) failed: $($_.Exception.Message)"
    }

    $oConnection.Password = $null
    if ($null -eq $Connection -or [object]::ReferenceEquals($Connection, $Global:ESXiAPI)) {
        $Global:ESXiAPI = $null
    }
}
