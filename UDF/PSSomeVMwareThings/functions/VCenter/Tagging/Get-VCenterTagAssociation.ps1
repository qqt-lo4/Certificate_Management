function Get-VCenterTagAssociation {
    <#
    .SYNOPSIS
        Retrieves the tags attached to a set of vCenter inventory objects.

    .DESCRIPTION
        Wraps POST /api/cis/tagging/tag-association?action=list-attached-tags-on-objects,
        the batch endpoint that answers "which tags are on these objects" in a
        single round-trip, as opposed to the per-object
        list-attached-tags variant.

        Object ids are sent in chunks of -BatchSize so a several-thousand-VM
        inventory does not build one oversized request body.

        Returns the association rows as they come back from the API
        (object_id + tag_ids), or a hashtable keyed by object id when
        -AsHashtable is set. Tag ids are opaque URNs - pipe them through
        Get-VCenterTag to obtain names.

        If -Connection is not provided, $Global:VCenterAPI is used as fallback.

    .PARAMETER Connection
        A vCenter connection object returned by Connect-VCenterAPI.
        If not provided, $Global:VCenterAPI is used as fallback.

    .PARAMETER ObjectId
        Managed object ids to look up (e.g. "vm-42"). Mandatory.

    .PARAMETER ObjectType
        vSphere managed object type the ids belong to. Default "VirtualMachine".
        All ids in one call must share the same type.

    .PARAMETER BatchSize
        Maximum number of object ids per request. Default 500.

    .PARAMETER AsHashtable
        Returns a hashtable mapping object id -> tag id array, instead of the raw
        association rows. Objects with no tag are absent from the result.

    .OUTPUTS
        PSCustomObject[] - association rows (object_id, tag_ids);
        or [hashtable] object id -> tag id array when -AsHashtable is set.

    .EXAMPLE
        Get-VCenterTagAssociation -ObjectId "vm-42","vm-43"

    .EXAMPLE
        # Full VM tag map, names resolved
        $aVMs   = Get-VCenterVM -All
        $hAssoc = Get-VCenterTagAssociation -ObjectId $aVMs.vm -AsHashtable
        $hTags  = Get-VCenterTag -TagId (($hAssoc.Values | ForEach-Object { $_ }) | Select-Object -Unique) -AsHashtable
        $hAssoc["vm-42"] | ForEach-Object { $hTags[$_].name }

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
        Requires: vCenter 7.0+ (/api namespace for the tagging service)

        1.0.0 - Initial version.
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Position = 0)]
        [object]$Connection,

        [Parameter(Mandatory)]
        [string[]]$ObjectId,

        [string]$ObjectType = "VirtualMachine",

        [int]$BatchSize = 500,

        [switch]$AsHashtable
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

    $aIds = @($ObjectId | Where-Object { $_ } | Select-Object -Unique)
    if ($aIds.Count -eq 0) {
        if ($AsHashtable) { return @{} } else { return @() }
    }

    $aResult = @()
    for ($iOffset = 0; $iOffset -lt $aIds.Count; $iOffset += $BatchSize) {
        $iEnd    = [Math]::Min($iOffset + $BatchSize - 1, $aIds.Count - 1)
        $aBatch  = @($aIds[$iOffset..$iEnd])

        Write-Progress -Activity "Retrieving tag associations" `
                       -Status "Objects $($iOffset + 1) - $($iEnd + 1) / $($aIds.Count)" `
                       -PercentComplete ((($iEnd + 1) / $aIds.Count) * 100)

        $hBody = @{
            object_ids = @($aBatch | ForEach-Object { @{ id = $_; type = $ObjectType } })
        }

        $aResult += @($oConnection.CallAPI("cis/tagging/tag-association", "POST",
                        @{ action = "list-attached-tags-on-objects" }, $hBody))
    }

    Write-Progress -Activity "Retrieving tag associations" -Completed

    if (-not $AsHashtable) {
        return $aResult
    }

    $hResult = @{}
    foreach ($oAssociation in $aResult) {
        $sId = $oAssociation.object_id.id
        if ($sId) { $hResult[$sId] = @($oAssociation.tag_ids) }
    }
    return $hResult
}
