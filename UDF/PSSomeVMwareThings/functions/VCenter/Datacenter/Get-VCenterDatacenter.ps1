function Get-VCenterDatacenter {
    <#
    .SYNOPSIS
        Retrieves one or more datacenters from a vCenter server.

    .DESCRIPTION
        Wraps the vSphere REST API endpoints for datacenter retrieval:
          - GET /api/vcenter/datacenter        → list of datacenters (with optional filters)
          - GET /api/vcenter/datacenter/{datacenter} → details of a single datacenter

        If -Connection is not provided, $Global:VCenterAPI is used as fallback.

        Filter parameters map directly to vSphere REST API filter names:
          filter.datacenters, filter.names, filter.folders

    .PARAMETER Connection
        A vCenter connection object returned by Connect-VCenterAPI.
        If not provided, $Global:VCenterAPI is used as fallback.

    .PARAMETER Datacenter
        The datacenter managed object ID (e.g. "datacenter-2").
        When specified, retrieves the full details of that single datacenter.

    .PARAMETER Datacenters
        Filter by one or more datacenter managed object IDs.

    .PARAMETER Names
        Filter by one or more datacenter names.

    .PARAMETER Folders
        Filter by one or more folder managed object IDs.

    .OUTPUTS
        PSCustomObject or PSCustomObject[].
        Single datacenter detail object, or array of datacenter summary objects.

    .EXAMPLE
        # Get all datacenters
        Get-VCenterDatacenter -Connection $vc

    .EXAMPLE
        # Get details of a specific datacenter
        Get-VCenterDatacenter -Connection $vc -Datacenter "datacenter-2"

    .EXAMPLE
        # Filter by name
        Get-VCenterDatacenter -Names "DC-Paris", "DC-Lyon"

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
        Requires: vCenter 6.5+ (vSphere REST API)
    #>
    [CmdletBinding(DefaultParameterSetName = "List")]
    Param(
        [Parameter(Position = 0)]
        [object]$Connection,

        [Parameter(Position = 1, ParameterSetName = "SingleDatacenter")]
        [string]$Datacenter,

        [Parameter(ParameterSetName = "List")]
        [string[]]$datacenters,

        [Parameter(ParameterSetName = "List")]
        [string[]]$names,

        [Parameter(ParameterSetName = "List")]
        [string[]]$folders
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

    if ($PSCmdlet.ParameterSetName -eq "SingleDatacenter") {
        return $oConnection.CallAPI("vcenter/datacenter/{datacenter}", "GET", @{ datacenter = $Datacenter })
    }

    $hArguments = Get-FunctionParameters -RemoveParam @("Connection")

    return $oConnection.CallAPI("vcenter/datacenter", "GET", $hArguments)
}
