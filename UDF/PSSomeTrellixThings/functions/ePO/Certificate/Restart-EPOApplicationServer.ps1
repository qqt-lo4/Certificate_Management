function Restart-EPOApplicationServer {
    <#
    .SYNOPSIS
        Restarts the ePO Application Server service (the Tomcat that serves the console)

    .DESCRIPTION
        Works on the ePO server through a PowerShell remoting session. The service is the one that
        runs "...\Server\bin\tomcat<version>.exe //RS//..." (EPOTOMCATSRV5100 for ePO 5.10). It is
        the only service that reads the console certificate: the Apache service ("Server", agent
        communication) and the Event Parser are not restarted. The console is unavailable while
        Tomcat starts again (often one to several minutes after the service is running).

    .PARAMETER Session
        PowerShell remoting session to the ePO server (administrator rights needed).

    .PARAMETER TimeoutSec
        Maximum wait for the service to be running again.

    .OUTPUTS
        [PSCustomObject]. Success, Error, ServiceName, ServiceState.

    .EXAMPLE
        Restart-EPOApplicationServer -Session $s

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0

        CHANGELOG:

        Version 1.0.0 - 2026-12-15 - Loïc Ade
            - Initial release
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Runspaces.PSSession]$Session,
        [ValidateRange(30, 3600)]
        [int]$TimeoutSec = 300
    )
    $oResult = Invoke-Command -Session $Session -ArgumentList (Get-EPOConsoleRemoteHelper), $TimeoutSec -ScriptBlock {
        param($Helper, $TimeoutSec)
        $ErrorActionPreference = 'Stop'
        . ([scriptblock]::Create($Helper))
        $hResult = [ordered]@{ Success = $false; Error = $null; ServiceName = $null; ServiceState = $null }
        try {
            $oConfig = Get-EpoConsoleConfig
            if (-not $oConfig.ServiceName) { throw 'The ePO Application Server service (Tomcat) was not found.' }
            $hResult.ServiceName = $oConfig.ServiceName
            $oService = Get-Service -Name $oConfig.ServiceName
            if ($oService.Status -eq 'Running') { $oService.Stop() }
            $oService.WaitForStatus('Stopped', [TimeSpan]::FromSeconds($TimeoutSec))
            $oService.Start()
            $oService.WaitForStatus('Running', [TimeSpan]::FromSeconds($TimeoutSec))
            $hResult.Success = $true
        } catch {
            $hResult.Error = $_.Exception.Message
        } finally {
            if ($hResult.ServiceName) { $hResult.ServiceState = [string](Get-Service -Name $hResult.ServiceName -ErrorAction SilentlyContinue).Status }
        }
        [pscustomobject]$hResult
    }
    return ($oResult | Select-Object -Property * -ExcludeProperty PSComputerName, RunspaceId, PSShowComputerName)
}
