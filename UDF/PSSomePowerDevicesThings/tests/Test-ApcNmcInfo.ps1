$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\functions\APC\NMC\Get-ApcNmcInfo.ps1')

function New-SshShell { param($Session, $Prompt, $TimeoutSec) [pscustomobject]@{ Name = 'test shell' } }
function Close-Shell { param($Shell) $script:Closed = $true }
function Invoke-ShellCommand {
    param($Shell, $Command, $TimeoutSec, [switch]$Raw)
    if ($Command -eq 'about') { return $script:About }
    if ($Command -eq 'ssl') { return $script:Ssl }
    throw "Unexpected command $Command"
}

$script:About = @'
about
E000: Success
Hardware Factory
---------------
Model Number:           AP4421

Network Management Card
---------------
Model Number:           AP9538
Hardware Revision:      05

Application Module
---------------
Version:                v6.5.6

APC OS(AOS)
---------------
Name:                   aos
Version:                v6.5.6

APC Boot Monitor
---------------
Version:                v1.0.8

apc>
'@
$session = [pscustomobject]@{ ComputerName = 'apc.example' }
foreach ($test in @(@{ Response = 'E101: Command Not Found'; Method = 'LegacyP15' }, @{ Response = 'E000: Success'; Method = 'SslCommand' })) {
    $script:Closed = $false
    $script:Ssl = $test.Response
    $result = Get-ApcNmcInfo -Session $session
    if ($result.CardModel -ne 'AP9538' -or $result.AosVersion -ne 'v6.5.6' -or $result.CertificateMethod -ne $test.Method -or -not $script:Closed) {
        throw 'Incorrect APC preflight result or shell cleanup.'
    }
}
$script:Ssl = 'E102: Permission denied'
$script:Closed = $false
$rejected = $false
try { Get-ApcNmcInfo -Session $session | Out-Null } catch { $rejected = $_.Exception.Message -like '*unrecognized response*' }
if (-not $rejected -or -not $script:Closed) { throw 'An unknown SSL response was accepted or the shell was not closed.' }
Write-Output 'APC read-only preflight tests passed.'