function Get-VCenterCluster {
    <#
    .SYNOPSIS
        Retrieves the clusters of a vCenter server.

    .DESCRIPTION
        Wraps GET /api/vcenter/cluster, which returns each cluster with its
        managed object id, name and whether HA and DRS are enabled.

        Hosts do not carry their cluster: the relation is read the other way
        round, by listing hosts with filter.clusters. This function provides the
        cluster list that makes such a mapping possible, and the names that turn
        cluster MoIDs into something readable.

        If -Connection is not provided, $Global:VCenterAPI is used as fallback.

        Filter parameters map directly to vSphere REST API filter names:
          filter.clusters, filter.names, filter.folders, filter.datacenters

    .PARAMETER Connection
        A vCenter connection object returned by Connect-VCenterAPI.
        If not provided, $Global:VCenterAPI is used as fallback.

    .PARAMETER AsHashtable
        Returns a hashtable indexed by cluster managed object id instead of the
        raw array, ready for O(1) MoID -> cluster resolution.

    .PARAMETER Clusters
        Filter by one or more cluster managed object IDs.

    .PARAMETER Names
        Filter by one or more cluster names.

    .PARAMETER Folders
        Filter by one or more folder managed object IDs.

    .PARAMETER Datacenters
        Filter by one or more datacenter managed object IDs.

    .OUTPUTS
        PSCustomObject[] - cluster summary objects (cluster, name, ha_enabled,
        drs_enabled), or [hashtable] indexed by cluster id when -AsHashtable is set.

    .EXAMPLE
        Get-VCenterCluster -Connection $vc

    .EXAMPLE
        # Map every host to its cluster
        foreach ($oCluster in (Get-VCenterCluster)) {
            Get-VCenterHost -clusters $oCluster.cluster | ForEach-Object { "$($_.name) -> $($oCluster.name)" }
        }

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

        [string[]]$clusters,
        [string[]]$names,
        [string[]]$folders,
        [string[]]$datacenters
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

    $aResult = @($oConnection.CallAPI("vcenter/cluster", "GET", $hArguments))

    if (-not $AsHashtable) {
        return $aResult
    }

    $hResult = @{}
    foreach ($oCluster in $aResult) {
        if ($oCluster.cluster) { $hResult[$oCluster.cluster] = $oCluster }
    }
    return $hResult
}
