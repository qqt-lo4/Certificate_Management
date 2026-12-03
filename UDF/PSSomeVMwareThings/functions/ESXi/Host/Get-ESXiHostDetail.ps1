function Get-ESXiHostDetail {
    <#
    .SYNOPSIS
        Reads the hardware and software details of a standalone ESXi host.

    .DESCRIPTION
        Retrieves the HostSystem summary of the host itself, the same data the
        vSphere Client shows on the host page: vendor, model, serial number, CPU,
        memory, ESXi build, uptime and maintenance mode.

        The whole "summary" property is requested rather than a list of leaf paths.
        A path that does not exist on a given ESXi version makes the host reject the
        entire request, and these hosts are precisely the old ones - asking for the
        parent object and reading what is inside survives that difference.

    .PARAMETER Connection
        The ESXi connection object. Defaults to $Global:ESXiAPI.

    .OUTPUTS
        PSCustomObject with one row for the host.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0

        History :
            1.0.0 - 2026-09-28 - Initial version
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Position = 0)]
        [object]$Connection
    )

    $oConnection = if ($Connection) { $Connection } else { $Global:ESXiAPI }
    if ($null -eq $oConnection) { throw "No ESXi connection available. Use Connect-ESXiHost first." }

    $aHost = @($oConnection.GetProperties("HostSystem", @($oConnection.HostMoRef), @("name", "summary", "vm")))
    if ($aHost.Count -eq 0) { return $null }

    $hHostProperties = $aHost[0].Properties
    $oSummary  = $hHostProperties["summary"]
    $oHardware = $oSummary.hardware
    $oProduct  = $oSummary.config.product
    $oRuntime  = $oSummary.runtime

    # The serial number has no field of its own: it sits in otherIdentifyingInfo, a
    # list of typed tags whose useful key differs per vendor. Values are reported as
    # the firmware gives them, placeholders included, because that is what an admin
    # reads on the console too.
    $sSerial = ""
    foreach ($sTagKey in @("ServiceTag", "SerialNumberTag", "EnclosureSerialNumberTag", "AssetTag")) {
        $oTag = @($oHardware.otherIdentifyingInfo |
                    Where-Object { $_ -and ([string]$_.identifierType.key) -eq $sTagKey } |
                    Where-Object { ([string]$_.identifierValue).Trim() }) | Select-Object -First 1
        if ($oTag) { $sSerial = ([string]$oTag.identifierValue).Trim(); break }
    }
    $sAllTags = (@($oHardware.otherIdentifyingInfo |
                    Where-Object { $_ -and ([string]$_.identifierValue).Trim() } |
                    ForEach-Object { "$([string]$_.identifierType.key)=$(([string]$_.identifierValue).Trim())" }) -join ", ")

    return [pscustomobject]@{
        Name              = [string]$hHostProperties["name"]
        Address           = $oConnection.Address
        Vendor            = [string]$oHardware.vendor
        Model             = [string]$oHardware.model
        SerialNumber      = $sSerial
        IdentifyingTags   = $sAllTags
        Uuid              = [string]$oHardware.uuid
        CpuModel          = [string]$oHardware.cpuModel
        CpuPackages       = [int]$oHardware.numCpuPkgs
        CpuCores          = [int]$oHardware.numCpuCores
        CpuThreads        = [int]$oHardware.numCpuThreads
        CpuMhz            = [int]$oHardware.cpuMhz
        MemoryBytes       = [int64]$oHardware.memorySize
        NicCount          = [int]$oHardware.numNics
        HbaCount          = [int]$oHardware.numHBAs
        ProductFullName   = [string]$oProduct.fullName
        ProductVersion    = [string]$oProduct.version
        ProductBuild      = [string]$oProduct.build
        ApiVersion        = [string]$oConnection.About.apiVersion
        BootTime          = [string]$oRuntime.bootTime
        PowerState        = [string]$oRuntime.powerState
        ConnectionState   = [string]$oRuntime.connectionState
        InMaintenanceMode = [string]$oRuntime.inMaintenanceMode
        UptimeSeconds     = [int]$oSummary.quickStats.uptime
        # The host knows its VMs without a second query, and the count is what makes
        # an idle host visible in an inventory.
        VMCount           = @($hHostProperties["vm"].ManagedObjectReference).Count
    }
}
