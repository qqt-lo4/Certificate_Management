function New-ESXiCertificateSigningRequest {
    <#
    .SYNOPSIS
        Makes a standalone ESXi host generate a new private key and the matching
        certificate signing request (CSR).

    .DESCRIPTION
        Calls GenerateCertificateSigningRequestByDn when a distinguished name is given,
        otherwise GenerateCertificateSigningRequest (CN = host FQDN, or management IP
        address with -UseIpAddressAsCommonName). Both exist since vSphere API 6.0.

        The private key is generated and kept by the host: it never leaves it. The
        certificate signed from this CSR is then installed with Set-ESXiHostCertificate
        (without -PrivateKey). The certificate currently in use is not changed by this
        call.

        Needs the Certificate.Manage privilege.

    .PARAMETER Connection
        The ESXi connection object (Connect-ESXiHost). Defaults to $Global:ESXiAPI.

    .PARAMETER DistinguishedName
        Subject of the CSR, e.g. "CN=esx01.contoso.com,O=Contoso,C=FR".

    .PARAMETER UseIpAddressAsCommonName
        Without DistinguishedName: use the management IP address of the host as CN
        instead of its FQDN.

    .OUTPUTS
        String: the CSR in PEM format.

    .EXAMPLE
        New-ESXiCertificateSigningRequest -Connection $c -DistinguishedName "CN=esx01.contoso.com" | Set-Content esx01.req

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0

        History :
            1.0.0 - 2026-12-03 - Initial version
    #>
    [CmdletBinding(DefaultParameterSetName = "Fqdn")]
    Param(
        [Parameter(Position = 0)]
        [object]$Connection,

        [Parameter(Mandatory, ParameterSetName = "Dn")]
        [string]$DistinguishedName,

        [Parameter(ParameterSetName = "Fqdn")]
        [switch]$UseIpAddressAsCommonName
    )

    $oConnection = if ($Connection) { $Connection } else { $Global:ESXiAPI }
    if ($null -eq $oConnection) { throw "New-ESXiCertificateSigningRequest : no ESXi connection. Use Connect-ESXiHost first." }

    $sManager = [System.Security.SecurityElement]::Escape((Get-ESXiCertificateManagerMoRef -Connection $oConnection))
    if ($PSCmdlet.ParameterSetName -eq "Dn") {
        $xResult = $oConnection.CallSOAP(@"
    <GenerateCertificateSigningRequestByDn xmlns="urn:vim25">
      <_this type="HostCertificateManager">$sManager</_this>
      <distinguishedName>$([System.Security.SecurityElement]::Escape($DistinguishedName))</distinguishedName>
    </GenerateCertificateSigningRequestByDn>
"@, $true)
        $sCSR = [string]$xResult.Envelope.Body.GenerateCertificateSigningRequestByDnResponse.returnval
    } else {
        $xResult = $oConnection.CallSOAP(@"
    <GenerateCertificateSigningRequest xmlns="urn:vim25">
      <_this type="HostCertificateManager">$sManager</_this>
      <useIpAddressAsCommonName>$(([bool]$UseIpAddressAsCommonName).ToString().ToLower())</useIpAddressAsCommonName>
    </GenerateCertificateSigningRequest>
"@, $true)
        $sCSR = [string]$xResult.Envelope.Body.GenerateCertificateSigningRequestResponse.returnval
    }
    if ($sCSR -notmatch "BEGIN (NEW )?CERTIFICATE REQUEST") {
        throw "The host $($oConnection.Address) did not return a certificate signing request."
    }
    return $sCSR
}
