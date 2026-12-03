function Get-ESXiVM {
    <#
    .SYNOPSIS
        Lists the virtual machines registered on a standalone ESXi host.

    .DESCRIPTION
        Reads the VM references the host itself holds, then their summary and guest
        information in a single RetrieveProperties call: name, guest host name and
        operating system, power state, allocated CPU and memory, IP addresses,
        provisioned storage and VMware Tools state.

        There is no folder, no cluster and no tag here: a standalone host has one
        datacenter and one root folder, and tags are a vCenter service. What this
        returns is everything such a host knows about its VMs.

    .PARAMETER Connection
        The ESXi connection object. Defaults to $Global:ESXiAPI.

    .OUTPUTS
        PSCustomObject[] - one row per registered VM.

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

    $aHost = @($oConnection.GetProperties("HostSystem", @($oConnection.HostMoRef), @("vm")))
    if ($aHost.Count -eq 0) { return @() }

    $aVMMoRef = @($aHost[0].Properties["vm"].ManagedObjectReference | ForEach-Object { [string]$_."#text" } | Where-Object { $_ })
    if ($aVMMoRef.Count -eq 0) { return @() }

    # config.version alongside the summary: the hardware version is the one field a
    # migration or a support case asks for that the summary does not carry.
    $aVM = @($oConnection.GetProperties("VirtualMachine", $aVMMoRef, @("name", "summary", "guest", "config.version")))

    $aResult = foreach ($oVM in $aVM) {
        $hVMProperties = $oVM.Properties
        $oSummary = $hVMProperties["summary"]
        $oGuest   = $hVMProperties["guest"]
        $oConfig  = $oSummary.config
        $oStorage = $oSummary.storage

        # A VM can hold several addresses (several NICs, IPv4 and IPv6): they are all
        # kept, in the order the guest reports them.
        $aIPAddress = @($oGuest.net.ipAddress | Where-Object { $_ }) + @($oGuest.ipAddress) |
                        Where-Object { "$_" } | Select-Object -Unique

        [pscustomobject]@{
            Name                = [string]$hVMProperties["name"]
            "Guest Host Name"   = [string]$oGuest.hostName
            # The guest tools name the running OS; the configured one is what the VM
            # was created as, and the two disagree often enough to keep both.
            "Operating System"  = [string](@($oGuest.guestFullName, $oConfig.guestFullName) | Where-Object { $_ } | Select-Object -First 1)
            "Configured OS"     = [string]$oConfig.guestFullName
            "Power State"       = [string]$oSummary.runtime.powerState
            "IP Address"        = ($aIPAddress -join ", ")
            "vCPU"              = [int]$oConfig.numCpu
            "Memory (bytes)"    = ([int64]$oConfig.memorySizeMB * 1MB)
            "Provisioned Disk (bytes)" = ([int64]$oStorage.committed + [int64]$oStorage.uncommitted)
            "Used Disk (bytes)" = [int64]$oStorage.committed
            "VM Hardware Version" = [string]$hVMProperties["config.version"]
            "VMware Tools"      = [string]$oGuest.toolsStatus
            "Tools Version"     = [string]$oGuest.toolsVersion
            "Annotation"        = [string]$oConfig.annotation
            "VM Path"           = [string]$oConfig.vmPathName
            "UUID"              = [string]$oConfig.uuid
            "Template"          = [string]$oConfig.template
            "ESXi Host"         = $oConnection.Address
            "VM MoRef"          = $oVM.MoRef
        }
    }

    return @($aResult) | Sort-Object -Property "Name"
}
