function Get-ApcNmcInfo {
    <#
    .SYNOPSIS
        Reads APC management card information and checks its SSL command.
    .DESCRIPTION
        Uses an existing authenticated SSH session to run the read-only commands
        about and ssl. E101 selects the legacy P15 transfer path; E000 indicates
        the ssl command exists. Other responses are rejected rather than guessed.
    .PARAMETER Session
        Authenticated session created by New-SshSession.
    .PARAMETER TimeoutSec
        Maximum time to wait for each command or the initial prompt.
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Mandatory)]
        [object]$Session,
        [ValidateRange(1, 3600)]
        [int]$TimeoutSec = 30
    )

    $oShell = $null
    try {
        $oShell = New-SshShell -Session $Session -Prompt '(?m)^apc>\s*$' -TimeoutSec $TimeoutSec -ErrorAction Stop
        $sAbout = [string](Invoke-ShellCommand -Shell $oShell -Command 'about' -TimeoutSec $TimeoutSec -Raw -ErrorAction Stop)
        if ($sAbout -notmatch '(?im)^\s*E000\s*:') { throw 'APC about command did not report success.' }
        $sSsl = [string](Invoke-ShellCommand -Shell $oShell -Command 'ssl' -TimeoutSec $TimeoutSec -Raw -ErrorAction Stop)
        $sMethod = if ($sSsl -match '(?im)^\s*E101\s*:') { 'LegacyP15' } elseif ($sSsl -match '(?im)^\s*E000\s*:') { 'SslCommand' } else { throw 'APC ssl command returned an unrecognized response; installation method cannot be determined.' }
        $oCard = [regex]::Match($sAbout, '(?ims)^\s*Network Management Card\s*\r?\n\s*-+\s*\r?\n(?<body>.*?)(?=\r?\n\s*\r?\n|\z)')
        $oAos = [regex]::Match($sAbout, '(?ims)^\s*APC OS\s*\(AOS\)\s*\r?\n\s*-+\s*\r?\n(?<body>.*?)(?=\r?\n\s*\r?\n|\z)')
        $oModel = if ($oCard.Success) { [regex]::Match($oCard.Groups['body'].Value, '(?im)^\s*Model Number\s*:\s*(?<value>\S+)') } else { $null }
        $oVersion = if ($oAos.Success) { [regex]::Match($oAos.Groups['body'].Value, '(?im)^\s*Version\s*:\s*(?<value>\S+)') } else { $null }
        if (-not $oModel -or -not $oModel.Success -or -not $oVersion -or -not $oVersion.Success) {
            throw 'APC about response did not contain a management card model and AOS version.'
        }
        [pscustomobject]@{
            ComputerName = $Session.ComputerName
            CardModel = $oModel.Groups['value'].Value
            AosVersion = $oVersion.Groups['value'].Value
            CertificateMethod = $sMethod
        }
    } finally {
        if ($oShell) { Close-Shell -Shell $oShell }
    }
}