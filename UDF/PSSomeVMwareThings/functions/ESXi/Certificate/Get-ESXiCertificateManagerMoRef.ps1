function Get-ESXiCertificateManagerMoRef {
    <#
    .SYNOPSIS
        Returns the managed object reference of the HostCertificateManager of a
        standalone ESXi host.

    .DESCRIPTION
        Reads HostSystem.configManager.certificateManager (vSphere API 6.0 and later).
        The reference is read rather than assumed: its value is not documented as a
        fixed name.

    .PARAMETER Connection
        The ESXi connection object (Connect-ESXiHost). Defaults to $Global:ESXiAPI.

    .OUTPUTS
        String: the MoRef value of the HostCertificateManager.

    .EXAMPLE
        Get-ESXiCertificateManagerMoRef -Connection $c

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0

        History :
            1.0.0 - 2026-12-03 - Initial version
    #>
    Param(
        [Parameter(Position = 0)]
        [object]$Connection
    )

    $oConnection = if ($Connection) { $Connection } else { $Global:ESXiAPI }
    if ($null -eq $oConnection) { throw "Get-ESXiCertificateManagerMoRef : no ESXi connection. Use Connect-ESXiHost first." }

    $aHost = @($oConnection.GetProperties("HostSystem", @($oConnection.HostMoRef), @("configManager.certificateManager")))
    $sMoRef = if ($aHost.Count -gt 0) { [string]$aHost[0].Properties["configManager.certificateManager"] } else { "" }
    if (-not $sMoRef) {
        throw "The host $($oConnection.Address) has no certificate manager (vSphere API 6.0 or later is needed)."
    }
    return $sMoRef
}
