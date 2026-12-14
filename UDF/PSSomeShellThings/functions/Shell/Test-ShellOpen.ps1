function Test-ShellOpen {
    <#
    .SYNOPSIS
        Tells whether the transport of a shell is still open.

    .PARAMETER Shell
        Shell.

    .OUTPUTS
        System.Boolean

    .EXAMPLE
        if (Test-ShellOpen $sh) { Close-Shell $sh }

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Mandatory, Position = 0)]
        [object]$Shell
    )
    $oTransport = $Shell.Transport
    return [bool](& $oTransport.IsOpen $oTransport)
}
