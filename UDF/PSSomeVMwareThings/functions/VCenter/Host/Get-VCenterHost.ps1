function Get-VCenterHost {
    <#
    .SYNOPSIS
        Retrieves one or more hosts from a vCenter server.

    .DESCRIPTION
        Wraps the vSphere REST API endpoints for host retrieval:
          - GET /api/vcenter/host → list of hosts (with optional filters)

        The vSphere REST API has a hard limit of 2500 hosts per call with no
        native pagination. Use -All to automatically split per datacenter and
        retrieve everything beyond that limit.

        Since every host belongs to exactly one datacenter, the per-datacenter
        split is exhaustive and produces no duplicates.

        If -Connection is not provided, $Global:VCenterAPI is used as fallback.

        Filter parameters map directly to vSphere REST API filter names:
          hosts, names, folders, datacenters, clusters, connection_states, standalone

    .PARAMETER Connection
        A vCenter connection object returned by Connect-VCenterAPI.
        If not provided, $Global:VCenterAPI is used as fallback.

    .PARAMETER All
        When specified, splits requests per datacenter to bypass the 2500 host
        hard limit and returns the complete host list.

    .PARAMETER Hosts
        Filter by one or more host managed object IDs.

    .PARAMETER Names
        Filter by one or more host names.

    .PARAMETER Folders
        Filter by one or more folder managed object IDs.

    .PARAMETER Datacenters
        Filter by one or more datacenter managed object IDs.

    .PARAMETER Clusters
        Filter by one or more cluster managed object IDs.

    .PARAMETER ConnectionStates
        Filter by connection state(s).
        Valid values: CONNECTED, DISCONNECTED, NOT_RESPONDING.

    .PARAMETER Standalone
        When set to $true, returns only standalone hosts (not part of a cluster).
        When set to $false, returns only hosts that are part of a cluster.

    .OUTPUTS
        PSCustomObject[]. Array of host summary objects.

    .EXAMPLE
        # Get all hosts (up to 2500)
        Get-VCenterHost -Connection $vc

    .EXAMPLE
        # Get ALL hosts regardless of count, split per datacenter
        Get-VCenterHost -Connection $vc -All

    .EXAMPLE
        # Get a specific host by MoID
        Get-VCenterHost -Hosts "host-42"

    .EXAMPLE
        # Filter by connection state
        Get-VCenterHost -ConnectionStates "CONNECTED"

    .NOTES
        Author  : Loïc Ade
        Version : 1.2.0
        Requires: vCenter 6.5+ (vSphere REST API)

        CHANGELOG:

        Version 1.2.0 - 2026-09-11 - Loic Ade
            - Corrected : -All sent "filter.datacenters", the query parameter name of
              the older /rest/ namespace. The connection targets /api/, which answers
              HTTP 400 on the prefixed form, so -All returned nothing on any vCenter.
            - Corrected : the datacenter list is now forced into an array. A single
              returned object gave an unreliable .Count, which passed the "-eq 0"
              guard as $null and then divided by zero in the progress bar.

        Version 1.1.0 - 2026-09-09 - Loic Ade
            - -All now attaches the originating datacenter object to each host as a
              "datacenter" property. The per-datacenter split already knew it; not
              exposing it forced callers to redo the mapping themselves.

        Version 1.0.0 - Loic Ade
            - Initial release.
        The vSphere REST API has no dedicated single-host endpoint — single host
        lookup is done via filter.hosts on the list endpoint.
        Hard limit of 2500 hosts per call — use -All to split per datacenter.
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Position = 0)]
        [object]$Connection,

        [switch]$All,

        [string[]]$hosts,
        [string[]]$names,
        [string[]]$folders,
        [string[]]$datacenters,
        [string[]]$clusters,
        [ValidateSet("CONNECTED", "DISCONNECTED", "NOT_RESPONDING")]
        [string[]]$connection_states,
        [bool]$standalone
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

    # Remove function-specific parameters that must not be forwarded to the API
    $hArguments = Get-FunctionParameters -RemoveParam @("Connection", "All")

    if (-not $All) {
        return $oConnection.CallAPI("vcenter/host", "GET", $hArguments)
    }

    # -All: split requests per datacenter to bypass the 2500 host hard limit.
    # Since every host belongs to exactly one datacenter, the split is exhaustive
    # and produces no duplicates.
    Write-Progress -Activity "Retrieving Hosts" -Status "Fetching datacenter list"
    # Forced into an array: on a single returned object .Count is not reliably 1, and
    # a $null total slips through the "-eq 0" guard to divide by zero below.
    $aDatacenters = @(Get-VCenterDatacenter -Connection $oConnection | Where-Object { $_ })

    if ($aDatacenters.Count -eq 0) {
        Write-Warning "No datacenters found on this vCenter."
        return @()
    }

    $aAllHosts = @()
    $iTotal    = $aDatacenters.Count
    $iIndex    = 0

    foreach ($oDatacenter in $aDatacenters) {
        $iIndex++
        # $iTotal is guarded rather than trusted: whatever shape the datacenter list
        # comes back in, a progress bar must never be what aborts the enumeration.
        if ($iTotal -gt 0) {
            Write-Progress -Activity "Retrieving Hosts" `
                           -Status "Datacenter $($oDatacenter.name) ($iIndex / $iTotal)" `
                           -PercentComplete (($iIndex / $iTotal) * 100)
        }

        $hDcArguments = $hArguments.Clone()
        # Plain "datacenters", not "filter.datacenters": the connection targets the
        # /api/ namespace, where the query parameters dropped the "filter." prefix
        # the older /rest/ namespace used. The prefixed form answers HTTP 400.
        $hDcArguments["datacenters"] = $oDatacenter.datacenter

        # The loop already knows which datacenter answered, but the API rows do not
        # carry it. Attaching it here saves every caller from rebuilding the mapping,
        # the same way Get-VCenterVM attaches the host to each VM.
        $aDcHosts = @($oConnection.CallAPI("vcenter/host", "GET", $hDcArguments))
        foreach ($oDcHost in $aDcHosts) {
            $oDcHost | Add-Member -NotePropertyName "datacenter" -NotePropertyValue $oDatacenter -Force
        }
        $aAllHosts += $aDcHosts
    }

    Write-Progress -Activity "Retrieving Hosts" -Completed

    return $aAllHosts
}
