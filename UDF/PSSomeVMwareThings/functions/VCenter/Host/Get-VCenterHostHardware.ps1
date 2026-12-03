function Get-VCenterHostHardware {
    <#
    .SYNOPSIS
        Retrieves the physical hardware and ESXi build of one or more hosts.

    .DESCRIPTION
        The vSphere Automation REST API (/api/vcenter/host) only returns the host
        MoID, name, connection state and power state - nothing about the machine
        itself. The hardware lives in the VIM object model, which vSphere 8.0
        Update 1 exposes over HTTP as the VI/JSON API at
        /sdk/vim25/{release}/{type}/{id}/{property}, with full parity with the
        historical SOAP Web Services API.

        This function reads the "summary" property of each HostSystem, which
        carries HostHardwareSummary (vendor, model, serial, CPU model and counts,
        memory, NIC and HBA counts) and HostConfigSummary.product (the ESXi
        version and build), plus the runtime state.

        The vmware-api-session-id issued by Connect-VCenterAPI is accepted by both
        API families, so no second authentication is needed. Requests are sent
        through the connection object, which keeps the 401 reconnect behaviour.

    .PARAMETER Connection
        A vCenter connection object returned by Connect-VCenterAPI.
        If not provided, $Global:VCenterAPI is used as fallback.

    .PARAMETER HostId
        One or more host managed object IDs (e.g. "host-16"), as returned in the
        "host" property by Get-VCenterHost.

    .PARAMETER ApiRelease
        VI/JSON release segment of the URL (e.g. "8.0.3.0"). When omitted the
        function probes the candidates in -ApiReleaseCandidate and caches the one
        the server accepts on the connection object, so the probe happens once per
        session rather than once per host.

    .PARAMETER ApiReleaseCandidate
        Releases to probe, newest first. Only used when -ApiRelease is omitted.

    .PARAMETER AsHashtable
        Returns a hashtable indexed by host MoID instead of the raw array.

    .OUTPUTS
        PSCustomObject[] - one row per host that answered, with HostId, Vendor,
        Model, SerialNumber, IdentifyingTags, CpuModel, CpuPackages, CpuCores, CpuThreads, CpuMhz,
        MemoryBytes, NicCount, HbaCount, ProductFullName, ProductVersion,
        ProductBuild, BootTime, InMaintenanceMode and UptimeSeconds.
        Or [hashtable] indexed by host MoID when -AsHashtable is set.

    .EXAMPLE
        $aHosts = Get-VCenterHost -All
        Get-VCenterHostHardware -HostId $aHosts.host

    .EXAMPLE
        $hHardware = Get-VCenterHostHardware -HostId $aHosts.host -AsHashtable
        $hHardware["host-16"].Model

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
        Requires: vCenter 8.0 Update 1+ (VI/JSON API). Older vCenters have no
                  JSON access to the VIM object model; the function warns once and
                  returns nothing rather than failing the caller.

        1.0.0 - Initial version.
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Position = 0)]
        [object]$Connection,

        [Parameter(Mandatory)]
        [string[]]$HostId,

        [string]$ApiRelease,

        [string[]]$ApiReleaseCandidate = @("9.0.0.0", "8.0.3.0", "8.0.2.0", "8.0.1.0"),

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

    $aIds = @($HostId | Where-Object { $_ } | Select-Object -Unique)
    if ($aIds.Count -eq 0) {
        if ($AsHashtable) { return @{} } else { return @() }
    }

    # The endpoint is outside the /api/ base, so the absolute URL is built here.
    # ResolveURL passes anything containing "://" through untouched.
    $sRoot = "https://$($oConnection.Address)`:$($oConnection.Port)/sdk/vim25"

    # Release discovery: cached on the connection so a run with several hosts, or
    # several calls, probes only once.
    $sRelease = if ($ApiRelease) {
        $ApiRelease
    } elseif ($oConnection.PSObject.Properties["VIJsonRelease"] -and $oConnection.VIJsonRelease) {
        $oConnection.VIJsonRelease
    } else {
        $sFound = ""
        foreach ($sCandidate in $ApiReleaseCandidate) {
            try {
                $null = $oConnection.CallAPI("$sRoot/$sCandidate/HostSystem/$($aIds[0])/summary", "GET")
                $sFound = $sCandidate
                break
            } catch {
                # Wrong release answers 404/400; keep probing.
                continue
            }
        }
        if ($sFound) {
            $oConnection | Add-Member -NotePropertyName "VIJsonRelease" -NotePropertyValue $sFound -Force
        }
        $sFound
    }

    if (-not $sRelease) {
        Write-Warning ("Get-VCenterHostHardware : the VI/JSON API answered none of the probed releases " +
                       "($($ApiReleaseCandidate -join ', ')). It requires vCenter 8.0 Update 1 or later; " +
                       "host hardware will not be reported.")
        if ($AsHashtable) { return @{} } else { return @() }
    }

    $aResult = @()
    $iIndex  = 0
    foreach ($sHostId in $aIds) {
        $iIndex++
        Write-Progress -Activity "Reading host hardware" -Status "$sHostId ($iIndex / $($aIds.Count))" `
                       -PercentComplete (($iIndex / $aIds.Count) * 100)

        # A host that is disconnected or not responding returns an error rather
        # than a summary; it must not cost the whole enumeration.
        $oSummary = try {
            $oConnection.CallAPI("$sRoot/$sRelease/HostSystem/$sHostId/summary", "GET")
        } catch {
            Write-Warning "Get-VCenterHostHardware : $sHostId - $($_.Exception.Message)"
            continue
        }
        if ($null -eq $oSummary) { continue }

        # The serial number is not a named field: it sits in otherIdentifyingInfo,
        # an array of typed tags whose useful keys differ per vendor.
        #
        # Values are reported exactly as the firmware gives them, placeholders included.
        # A board whose SMBIOS was never programmed answers "Default string" or "To Be
        # Filled By O.E.M." (Broadcom KB 384493), and that is precisely what an admin
        # reads in the vSphere Client or on the console. Rewriting it to a blank would
        # make the CMDB disagree with every other view of the same machine.
        $sSerial = ""
        foreach ($sTagKey in @("ServiceTag", "SerialNumberTag", "EnclosureSerialNumberTag", "AssetTag")) {
            $oTag = @($oSummary.hardware.otherIdentifyingInfo |
                        Where-Object { $_ -and ([string]$_.identifierType.key) -eq $sTagKey } |
                        Where-Object { ([string]$_.identifierValue).Trim() }) | Select-Object -First 1
            if ($oTag) { $sSerial = ([string]$oTag.identifierValue).Trim(); break }
        }
        # The whole tag set is kept alongside, so a placeholder in the first key never
        # hides a real serial sitting in another one.
        $sAllTags = (@($oSummary.hardware.otherIdentifyingInfo |
                        Where-Object { $_ -and ([string]$_.identifierValue).Trim() } |
                        ForEach-Object { "$([string]$_.identifierType.key)=$(([string]$_.identifierValue).Trim())" }) -join ", ")

        $aResult += [pscustomobject]@{
            HostId            = $sHostId
            Vendor            = [string]$oSummary.hardware.vendor
            Model             = [string]$oSummary.hardware.model
            SerialNumber      = $sSerial
            IdentifyingTags   = $sAllTags
            Uuid              = [string]$oSummary.hardware.uuid
            CpuModel          = [string]$oSummary.hardware.cpuModel
            CpuPackages       = [int]$oSummary.hardware.numCpuPkgs
            CpuCores          = [int]$oSummary.hardware.numCpuCores
            CpuThreads        = [int]$oSummary.hardware.numCpuThreads
            CpuMhz            = [int]$oSummary.hardware.cpuMhz
            MemoryBytes       = [int64]$oSummary.hardware.memorySize
            NicCount          = [int]$oSummary.hardware.numNics
            HbaCount          = [int]$oSummary.hardware.numHBAs
            ProductFullName   = [string]$oSummary.config.product.fullName
            ProductVersion    = [string]$oSummary.config.product.version
            ProductBuild      = [string]$oSummary.config.product.build
            BootTime          = [string]$oSummary.runtime.bootTime
            InMaintenanceMode = [bool]$oSummary.runtime.inMaintenanceMode
            UptimeSeconds     = [int]$oSummary.quickStats.uptime
        }
    }
    Write-Progress -Activity "Reading host hardware" -Completed

    if (-not $AsHashtable) {
        return $aResult
    }

    $hResult = @{}
    foreach ($oRow in $aResult) { $hResult[$oRow.HostId] = $oRow }
    return $hResult
}
