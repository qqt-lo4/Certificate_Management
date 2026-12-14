function Close-Shell {
    <#
    .SYNOPSIS
        Closes a shell (SSH: the channel, the SSH session stays open; Telnet: the connection).

    .PARAMETER Shell
        Shell (New-SshShell, New-TelnetSession...).

    .EXAMPLE
        Close-Shell $sh

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [object]$Shell
    )
    process {
        Assert-Shell $Shell
        $oTransport = $Shell.Transport
        & $oTransport.Close $oTransport
    }
}
