function New-ShellState {
    <#
    .SYNOPSIS
        Creates a shell object over a transport (SSH channel, Telnet connection...).

    .DESCRIPTION
        Used by the protocol modules (PSSomeSshThings, PSSomeTelnetThings) to build the object that
        Invoke-ShellCommand, Send-ShellText, Read-ShellText, Wait-ShellPattern and Close-Shell work on.

        The transport is an object with:
        - Name, ComputerName: shown in messages;
        - Receive: scriptblock ($Transport, [int]$WaitMs) returning the bytes received (waits up to
          WaitMs when nothing is there; may return no byte);
        - Send: scriptblock ($Transport, [byte[]]$Data);
        - IsOpen: scriptblock ($Transport) returning whether data can still come and be sent;
        - Close: scriptblock ($Transport);
        - optional, for Enter-Shell: Resize, scriptblock ($Transport, [int]$Columns, [int]$Rows)
          telling the server the new terminal size, and Columns / Rows, the current size.

    .PARAMETER Transport
        Transport object.

    .PARAMETER Prompt
        Regular expression of the prompt, anchored at the end (e.g. '[\w\-\.\(\)]+[>#]\s*$').

    .PARAMETER NewLine
        Line ending sent after each command.

    .PARAMETER PagerPattern
        Regular expression of the pager prompts; empty to disable the automatic answer.

    .PARAMETER PagerResponse
        Text sent to a pager prompt.

    .PARAMETER Encoding
        Text encoding (UTF-8 without BOM by default).

    .PARAMETER TypeName
        Additional type name (e.g. PSSomeSshThings.Shell).

    .OUTPUTS
        PSCustomObject (PSSomeShellThings.Shell).

    .EXAMPLE
        $oShell = New-ShellState -Transport $oTransport -Prompt '#\s*$'

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Mandatory)]
        [object]$Transport,
        [string]$Prompt,
        [string]$NewLine = "`r",
        [AllowEmptyString()]
        [string]$PagerPattern = '--\s?[Mm]ore\s?--|<--- More --->|Press any key to continue|-- More --',
        [string]$PagerResponse = " ",
        [System.Text.Encoding]$Encoding,
        [string]$TypeName
    )
    foreach ($sMember in "Receive", "Send", "IsOpen", "Close") {
        if ($Transport.$sMember -isnot [scriptblock]) { throw "New-ShellState: the transport has no '$sMember' scriptblock." }
    }
    if ($null -eq $Encoding) { $Encoding = New-Object System.Text.UTF8Encoding $false }
    $oShell = [pscustomobject]@{
        PSTypeName    = "PSSomeShellThings.Shell"
        Transport     = $Transport
        ComputerName  = $Transport.ComputerName
        Prompt        = $Prompt
        NewLine       = $NewLine
        PagerPattern  = $PagerPattern
        PagerResponse = $PagerResponse
        Encoding      = $Encoding
        Decoder       = $Encoding.GetDecoder()
        Buffer        = New-Object System.Text.StringBuilder
        EscapeCarry   = ""
        PendingReturn = $false
        InitialOutput = ""
    }
    if ($TypeName) { $oShell.PSObject.TypeNames.Insert(0, $TypeName) }
    return $oShell
}
