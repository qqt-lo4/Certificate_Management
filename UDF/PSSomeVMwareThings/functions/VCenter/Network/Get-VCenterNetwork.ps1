function Get-VCenterNetwork {
    <#
    .SYNOPSIS
        Retrieves the networks (port groups) known to a vCenter server.

    .DESCRIPTION
        Wraps GET /api/vcenter/network, which returns every network backing a VM
        NIC: standard port groups, distributed port groups and opaque networks
        (NSX). Each row carries the managed object id, the display name and the
        network type.

        This is the lookup table needed to turn the network MoIDs found under a
        VM's nics[].backing.network into readable port group names, since the VM
        endpoints only ever return the id.

        If -Connection is not provided, $Global:VCenterAPI is used as fallback.

        Filter parameters map directly to vSphere REST API filter names:
          filter.networks, filter.names, filter.folders, filter.datacenters,
          filter.types

    .PARAMETER Connection
        A vCenter connection object returned by Connect-VCenterAPI.
        If not provided, $Global:VCenterAPI is used as fallback.

    .PARAMETER AsHashtable
        Returns a hashtable indexed by network managed object id instead of the
        raw array, ready for O(1) MoID -> name resolution.

    .PARAMETER Networks
        Filter by one or more network managed object IDs.

    .PARAMETER Names
        Filter by one or more network names.

    .PARAMETER Folders
        Filter by one or more folder managed object IDs.

    .PARAMETER Datacenters
        Filter by one or more datacenter managed object IDs.

    .PARAMETER Types
        Filter by network type(s).
        Valid values: STANDARD_PORTGROUP, DISTRIBUTED_PORTGROUP, OPAQUE_NETWORK.

    .OUTPUTS
        PSCustomObject[] - array of network summary objects (network, name, type),
        or [hashtable] indexed by network id when -AsHashtable is set.

    .EXAMPLE
        Get-VCenterNetwork -Connection $vc

    .EXAMPLE
        # Resolve a VM NIC backing to its port group name
        $hNetworks = Get-VCenterNetwork -AsHashtable
        $hNetworks["network-15"].name

    .EXAMPLE
        # Distributed port groups only
        Get-VCenterNetwork -types "DISTRIBUTED_PORTGROUP"

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
        Requires: vCenter 6.5+ (vSphere REST API)

        1.0.0 - Initial version.
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Position = 0)]
        [object]$Connection,

        [switch]$AsHashtable,

        [string[]]$networks,
        [string[]]$names,
        [string[]]$folders,
        [string[]]$datacenters,
        [ValidateSet("STANDARD_PORTGROUP", "DISTRIBUTED_PORTGROUP", "OPAQUE_NETWORK")]
        [string[]]$types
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
    $hArguments = Get-FunctionParameters -RemoveParam @("Connection", "AsHashtable")

    $aResult = @($oConnection.CallAPI("vcenter/network", "GET", $hArguments))

    if (-not $AsHashtable) {
        return $aResult
    }

    $hResult = @{}
    foreach ($oNetwork in $aResult) {
        if ($oNetwork.network) { $hResult[$oNetwork.network] = $oNetwork }
    }
    return $hResult
}
