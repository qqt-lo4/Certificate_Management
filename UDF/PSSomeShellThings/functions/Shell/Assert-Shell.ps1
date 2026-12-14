function Assert-Shell {
    <#
    .SYNOPSIS
        Checks that an object is a shell made by New-ShellState, and optionally that it is open (internal).

    .PARAMETER Shell
        Object to check.

    .PARAMETER Open
        Also require the transport to be open (to send data).

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param($Shell, [switch]$Open)
    if ($null -eq $Shell -or $Shell.PSObject.TypeNames -notcontains "PSSomeShellThings.Shell") {
        throw "A shell is expected (New-SshShell, New-TelnetSession...)."
    }
    if ($Open -and -not (Test-ShellOpen $Shell)) { throw "The $($Shell.Transport.Name) shell to $($Shell.ComputerName) is closed." }
}
