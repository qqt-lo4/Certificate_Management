function Get-VCenterTag {
    <#
    .SYNOPSIS
        Retrieves the vSphere tags defined on a vCenter server, with their category.

    .DESCRIPTION
        Walks the vSphere Automation tagging API:
          - GET /api/cis/tagging/tag                  -> tag id list
          - GET /api/cis/tagging/tag/{tag_id}         -> name, description, category_id
          - GET /api/cis/tagging/category/{category_id} -> category name

        The list endpoint only returns opaque ids, so one detail call per tag is
        unavoidable. Category names are resolved once each and cached for the
        duration of the call, since many tags share a category.

        Returns flat objects (id, name, description, category_id, category_name)
        rather than the raw API shape, so callers can index by id without
        re-walking nested models.

        If -Connection is not provided, $Global:VCenterAPI is used as fallback.

    .PARAMETER Connection
        A vCenter connection object returned by Connect-VCenterAPI.
        If not provided, $Global:VCenterAPI is used as fallback.

    .PARAMETER TagId
        Restricts resolution to the given tag ids instead of every tag on the
        server. Use it when the attached tag ids are already known (from
        Get-VCenterTagAssociation) to avoid resolving the whole tag library.

    .PARAMETER AsHashtable
        Returns a hashtable indexed by tag id instead of the raw array, ready for
        O(1) tag id -> name resolution.

    .OUTPUTS
        PSCustomObject[] - id, name, description, category_id, category_name;
        or [hashtable] indexed by tag id when -AsHashtable is set.

    .EXAMPLE
        Get-VCenterTag -Connection $vc

    .EXAMPLE
        # Resolve only the tags actually attached to something
        $hTags = Get-VCenterTag -TagId $aAttachedIds -AsHashtable
        $hTags["urn:vmomi:InventoryServiceTag:1234:GLOBAL"].name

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

        [string[]]$TagId,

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

    $aTagIds = if ($TagId) {
        @($TagId | Where-Object { $_ } | Select-Object -Unique)
    } else {
        @($oConnection.CallAPI("cis/tagging/tag", "GET"))
    }

    $aResult      = @()
    $hCategories  = @{}
    $iTotal       = $aTagIds.Count
    $iIndex       = 0

    foreach ($sTagId in $aTagIds) {
        $iIndex++
        Write-Progress -Activity "Retrieving vSphere tags" `
                       -Status "Tag $iIndex / $iTotal" `
                       -PercentComplete (($iIndex / [Math]::Max($iTotal, 1)) * 100)

        # A tag deleted between the list call and this one returns 404; skip it
        # rather than aborting the whole enumeration.
        $oTag = try {
            $oConnection.CallAPI("cis/tagging/tag/{tag_id}", "GET", @{ tag_id = $sTagId })
        } catch {
            Write-Warning "Get-VCenterTag : unable to read tag '$sTagId' - $($_.Exception.Message)"
            continue
        }

        $sCategoryId   = $oTag.category_id
        $sCategoryName = $null
        if ($sCategoryId) {
            if (-not $hCategories.ContainsKey($sCategoryId)) {
                $hCategories[$sCategoryId] = try {
                    ($oConnection.CallAPI("cis/tagging/category/{category_id}", "GET", @{ category_id = $sCategoryId })).name
                } catch {
                    $null
                }
            }
            $sCategoryName = $hCategories[$sCategoryId]
        }

        $aResult += [pscustomobject]@{
            id            = $sTagId
            name          = $oTag.name
            description   = $oTag.description
            category_id   = $sCategoryId
            category_name = $sCategoryName
        }
    }

    Write-Progress -Activity "Retrieving vSphere tags" -Completed

    if (-not $AsHashtable) {
        return $aResult
    }

    $hResult = @{}
    foreach ($oTag in $aResult) { $hResult[$oTag.id] = $oTag }
    return $hResult
}
