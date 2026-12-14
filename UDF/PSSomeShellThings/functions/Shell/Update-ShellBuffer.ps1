function Update-ShellBuffer {
    <#
    .SYNOPSIS
        Reads what the shell has sent, waiting up to WaitMs for something new (internal).

    .DESCRIPTION
        Takes the bytes from the transport, decodes them (a character cut between two reads is
        completed later), cleans them into the buffer and answers a pager prompt found at the end
        of the buffer.

    .PARAMETER Shell
        Shell (New-ShellState).

    .PARAMETER WaitMs
        Maximum wait for new data.

    .OUTPUTS
        System.Int32: number of bytes received.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param($Shell, [int]$WaitMs)
    $oTransport = $Shell.Transport
    $aBytes = & $oTransport.Receive $oTransport $WaitMs
    if ($null -eq $aBytes -or $aBytes.Length -eq 0) { return 0 }
    $aChars = New-Object char[] ($Shell.Encoding.GetMaxCharCount($aBytes.Length))
    $iChars = $Shell.Decoder.GetChars($aBytes, 0, $aBytes.Length, $aChars, 0)
    Add-ShellText $Shell (New-Object string ($aChars, 0, $iChars))
    if ($Shell.PagerPattern) {
        $sBuffer = $Shell.Buffer.ToString()
        $oPager = [regex]::Match($sBuffer, "($($Shell.PagerPattern))[ \t]*$")
        if ($oPager.Success) {
            $Shell.Buffer.Length = $oPager.Index
            & $oTransport.Send $oTransport ($Shell.Encoding.GetBytes($Shell.PagerResponse))
        }
    }
    return $aBytes.Length
}
