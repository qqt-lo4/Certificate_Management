function Enter-Shell {
    <#
    .SYNOPSIS
        Uses a shell interactively in the current console (Ctrl+] to leave).

    .DESCRIPTION
        Works with any shell: SSH (New-SshShell), Telnet (New-TelnetSession)... Keys are sent as a
        terminal sends them (arrows, function keys, Ctrl+C...) and the output is written as is: a
        console that understands VT sequences (Windows Terminal, PowerShell 7) shows colors and
        full-screen applications. When the transport supports it, the terminal size follows the
        console window.

        Ctrl+] gives the hand back to PowerShell: the shell stays open (unless -Close), so a script
        can go on with Invoke-ShellCommand; its terminal size is set back to what it was. Text
        received but not read yet by a script is shown first.

    .PARAMETER Shell
        Shell (New-SshShell, New-TelnetSession...).

    .PARAMETER Close
        Close the shell when leaving.

    .EXAMPLE
        $t = New-TelnetSession sw-old-01 -Credential $cred -Prompt '[>#]\s*$'
        Enter-Shell $t

    .EXAMPLE
        New-SshShell $s | Enter-Shell -Close

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [object]$Shell,
        [switch]$Close
    )
    process {
        Assert-Shell $Shell -Open
        if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) { throw "Enter-Shell needs an interactive console." }
        $oTransport = $Shell.Transport
        $bResize = $oTransport.PSObject.Properties["Resize"] -and $oTransport.Resize -is [scriptblock]
        $iFormerColumns = $oTransport.Columns; $iFormerRows = $oTransport.Rows
        $iColumns = [Console]::WindowWidth; $iRows = [Console]::WindowHeight
        if ($bResize) { & $oTransport.Resize $oTransport $iColumns $iRows }
        Write-Host "Connected to $($Shell.ComputerName) ($($oTransport.Name)). Ctrl+] to leave." -ForegroundColor DarkGray
        if ($Shell.Buffer.Length -gt 0) {
            [Console]::Out.Write($Shell.Buffer.ToString())
            $Shell.Buffer.Length = 0
        }
        $bTreatCtrlC = [Console]::TreatControlCAsInput
        $bLeft = $false
        try {
            [Console]::TreatControlCAsInput = $true
            while (Test-ShellOpen $Shell) {
                while ([Console]::KeyAvailable) {
                    $oKey = [Console]::ReadKey($true)
                    if (($oKey.Key -eq [ConsoleKey]::Oem6 -and ($oKey.Modifiers -band [ConsoleModifiers]::Control)) -or $oKey.KeyChar -eq [char]29) { $bLeft = $true; break }
                    & $oTransport.Send $oTransport (ConvertTo-ShellTerminalInput -Key $oKey -Encoding $Shell.Encoding)
                }
                if ($bLeft) { break }
                $aBytes = & $oTransport.Receive $oTransport 20
                if ($null -ne $aBytes -and $aBytes.Length -gt 0) {
                    $aChars = New-Object char[] ($Shell.Encoding.GetMaxCharCount($aBytes.Length))
                    $iChars = $Shell.Decoder.GetChars($aBytes, 0, $aBytes.Length, $aChars, 0)
                    [Console]::Out.Write($aChars, 0, $iChars)
                }
                if ($bResize -and ([Console]::WindowWidth -ne $iColumns -or [Console]::WindowHeight -ne $iRows)) {
                    $iColumns = [Console]::WindowWidth; $iRows = [Console]::WindowHeight
                    & $oTransport.Resize $oTransport $iColumns $iRows
                }
            }
        } finally {
            [Console]::TreatControlCAsInput = $bTreatCtrlC
            Write-Host ""
            if (-not (Test-ShellOpen $Shell)) {
                Write-Host "Connection to $($Shell.ComputerName) closed." -ForegroundColor DarkGray
            } elseif ($Close) {
                Close-Shell $Shell
                Write-Host "Connection to $($Shell.ComputerName) closed." -ForegroundColor DarkGray
            } else {
                if ($bResize -and $iFormerColumns -gt 0 -and $iFormerRows -gt 0) { & $oTransport.Resize $oTransport $iFormerColumns $iFormerRows }
                Write-Host "Back to PowerShell; the shell to $($Shell.ComputerName) stays open (Close-Shell to close it)." -ForegroundColor DarkGray
            }
        }
    }
}
