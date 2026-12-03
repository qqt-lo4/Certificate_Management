function Get-VCenterVM {
    <#
    .SYNOPSIS
        Retrieves one or more virtual machines from a vCenter server.

    .DESCRIPTION
        Wraps the vSphere REST API endpoints for VM retrieval:
          - GET /api/vcenter/vm          → list of VMs (with optional filters)
          - GET /api/vcenter/vm/{vm}     → details of a single VM

        When the -VM parameter is provided, the single-VM endpoint is called and
        all filter parameters are ignored. Otherwise, all provided filter parameters
        are forwarded as query string arguments to the list endpoint.

        Use -All to bypass pagination and retrieve the complete list of VMs.
        Without -All, only the first page of results is returned (up to 1000 VMs).

        If -Connection is not provided, the function falls back to $Global:VCenterAPI.

        Filter parameters map directly to vSphere REST API filter names:
          filter.vms, filter.names, filter.folders, filter.datacenters,
          filter.hosts, filter.clusters, filter.resource_pools,
          filter.power_states

    .PARAMETER Connection
        A vCenter connection object returned by Connect-VCenterAPI.
        If not provided, $Global:VCenterAPI is used as fallback.

    .PARAMETER VM
        The VM managed object ID (e.g. "vm-42").
        When specified, retrieves the full details of that single VM.

    .PARAMETER All
        When specified, iterates through all pages and returns the complete VM list.
        Cannot be used with -VM.

    .PARAMETER VMs
        Filter by one or more VM managed object IDs.

    .PARAMETER Names
        Filter by one or more VM names.

    .PARAMETER Folders
        Filter by one or more folder managed object IDs.

    .PARAMETER Datacenters
        Filter by one or more datacenter managed object IDs.

    .PARAMETER Hosts
        Filter by one or more host managed object IDs.

    .PARAMETER Clusters
        Filter by one or more cluster managed object IDs.

    .PARAMETER ResourcePools
        Filter by one or more resource pool managed object IDs.

    .PARAMETER PowerStates
        Filter by power state(s). Valid values: POWERED_ON, POWERED_OFF, SUSPENDED.

    .OUTPUTS
        PSCustomObject or PSCustomObject[].
        Single VM detail object, or array of VM summary objects.

    .EXAMPLE
        # Get all VMs using explicit connection
        Get-VCenterVM -Connection $vc -All

    .EXAMPLE
        # Get all VMs using global connection
        Connect-VCenterAPI -Address "vcenter.lab.local" -Credential $cred -GlobalVar
        Get-VCenterVM -All

    .EXAMPLE
        # Get details of a specific VM
        Get-VCenterVM -VM "vm-42"

    .EXAMPLE
        # Filter by name and power state, all pages
        Get-VCenterVM -Names "SRV-WEB01","SRV-WEB02" -PowerStates "POWERED_ON" -All

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.1

        CHANGELOG:

        Version 1.0.1 - 2026-09-11 - Loic Ade
            - Corrected : the host list is now forced into an array. A single returned
              object gave an unreliable .Count, which passed the "-eq 0" guard as
              $null and then divided by zero in the progress bar.

        Version 1.0.0 - Loic Ade
            - Initial release.
        Requires: vCenter 6.5+ (vSphere REST API)
    #>
    [CmdletBinding(DefaultParameterSetName = "List")]
    Param(
        [Parameter(Position = 0)]
        [object]$Connection,

        [Parameter(ParameterSetName = "SingleVM")]
        [string]$VM,

        [Parameter(ParameterSetName = "List")]
        [switch]$All,

        [Parameter(ParameterSetName = "List")]
        [string[]]$vms,

        [Parameter(ParameterSetName = "List")]
        [string[]]$names,

        [Parameter(ParameterSetName = "List")]
        [string[]]$folders,

        [Parameter(ParameterSetName = "List")]
        [string[]]$datacenters,

        [Parameter(ParameterSetName = "List")]
        [string[]]$hosts,

        [Parameter(ParameterSetName = "List")]
        [string[]]$clusters,

        [Parameter(ParameterSetName = "List")]
        [string[]]$resource_pools,

        [Parameter(ParameterSetName = "List")]
        [ValidateSet("POWERED_ON", "POWERED_OFF", "SUSPENDED")]
        [string[]]$power_states,

        [Parameter(ParameterSetName = "List")]
        [switch]$Detailed,

        [Parameter(ParameterSetName = "List")]
        [ValidateSet("guest_identity")]
        [string[]]$ExpandProperty
    )

    # Resolve connection: use provided value or fall back to global variable
    $oConnection = if ($PSBoundParameters.ContainsKey("Connection")) {
        $Connection
    } else {
        $Global:VCenterAPI
    }

    if ($null -eq $oConnection) {
        throw "No vCenter connection available. Please provide -Connection or call Connect-VCenterAPI -GlobalVar first."
    }

    if ($PSCmdlet.ParameterSetName -eq "SingleVM") {
        return $oConnection.CallAPI("vcenter/vm/{vm}", "GET", @{ vm = $VM })
    }

    # Remove function-specific parameters that must not be forwarded to the API
    $hArguments = Get-FunctionParameters -RemoveParam @("Connection", "All", "Detailed", "ExpandProperty")

    if ($All) {
        Write-Progress -Activity "Retrieving VMs" -Status "Fetching host list"
        # Forced into an array: on a single returned object .Count is not reliably 1,
        # and a $null total slips through the "-eq 0" guard to divide by zero below.
        $aHosts = @(Get-VCenterHost -Connection $oConnection | Where-Object { $_ })

        if ($aHosts.Count -eq 0) {
            Write-Warning "No hosts found on this vCenter."
            return @()
        }

        $aAllVMs = @()
        $iTotal  = $aHosts.Count
        $iIndex  = 0

        foreach ($oHost in $aHosts) {
            $iIndex++
            if ($iTotal -gt 0) {
                Write-Progress -Activity "Retrieving VMs" `
                               -Status "Host $($oHost.name) ($iIndex / $iTotal)" `
                               -PercentComplete (($iIndex / $iTotal) * 100)
            }

            $hHostArguments = $hArguments.Clone()
            $hHostArguments["hosts"] = $oHost.host

            $aHostVMs = $oConnection.CallAPI("vcenter/vm", "GET", $hHostArguments)

            # Attach the host object to each VM for easy cross-referencing
            foreach ($oVM in $aHostVMs) {
                $oVM | Add-Member -NotePropertyName "host" -NotePropertyValue $oHost -Force
            }

            $aAllVMs += $aHostVMs
        }

        Write-Progress -Activity "Retrieving VMs" -Completed

        if ($Detailed) {
            $iTotal  = $aAllVMs.Count
            $iIndex  = 0
            $aAllVMs = $aAllVMs | ForEach-Object {
                $iIndex++
                if ($iTotal -gt 0) {
                    Write-Progress -Activity "Fetching VM details" `
                                -Status "$($_.name) ($iIndex / $iTotal)" `
                                -PercentComplete (($iIndex / $iTotal) * 100)
                }

                $oDetail = $oConnection.CallAPI("vcenter/vm/{vm}", "GET", @{ vm = $_.vm })

                # Merge summary fields (name, power_state, host...) into the detail object
                $oDetail | Add-Member -NotePropertyName "vm"          -NotePropertyValue $_.vm          -Force
                $oDetail | Add-Member -NotePropertyName "name"        -NotePropertyValue $_.name        -Force
                $oDetail | Add-Member -NotePropertyName "power_state" -NotePropertyValue $_.power_state -Force
                if ($_.host) {
                    $oDetail | Add-Member -NotePropertyName "host" -NotePropertyValue $_.host -Force
                }

                # Expand properties via additional API calls
                if ($ExpandProperty -contains "guest_identity") {
                    try {
                        $oIdentity = $oConnection.CallAPI("vcenter/vm/{vm}/guest/identity", "GET", @{ vm = $_.vm })
                        # Replace guest_OS with the full identity object
                        $oDetail | Add-Member -NotePropertyName "guest_OS" -NotePropertyValue $oIdentity -Force
                    } catch {
                        # Tools not installed or not running — keep original guest_OS value
                    }
                }
                
                $oDetail
            }
            Write-Progress -Activity "Fetching VM details" -Completed
        }

        return $aAllVMs
    }

    return $oConnection.CallAPI("vcenter/vm", "GET", $hArguments)
}
