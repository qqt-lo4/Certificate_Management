function Set-ESXiHostCertificate {
    <#
    .SYNOPSIS
        Installs a new SSL certificate on a standalone ESXi host.

    .DESCRIPTION
        Two ways, depending on where the private key comes from:
          - Without -PrivateKey: the key is the one the host generated with the last
            New-ESXiCertificateSigningRequest; the certificate must have been signed from
            that CSR. Works since vSphere API 6.0.
          - With -PrivateKey: the key is first provisioned with ProvisionServerPrivateKey,
            then the certificate is installed. Needs vSphere API 8.0.3.0 (ESXi 8.0 Update 3)
            or later.

        The certificate is installed with InstallServerCertificate; the host checks that
        it matches the key and refuses it otherwise.

        With -NotifyServices, NotifyAffectedServices then tells the host services to use
        the new certificate now (vSphere API 8.0.1.0 or later); existing connections keep
        the old one, new connections get the new one. Without it, or on an older host,
        the management agents (hostd) must be restarted for the certificate to be used:
        from the DCUI (Troubleshooting Options > Restart Management Agents) or with
        "/etc/init.d/hostd restart" in an SSH session. Virtual machines keep running.

        The trusted CA list of the host is not changed.

        Needs the Certificate.Manage privilege.

    .PARAMETER Connection
        The ESXi connection object (Connect-ESXiHost). Defaults to $Global:ESXiAPI.

    .PARAMETER Certificate
        The certificate in PEM format, or an X509Certificate2.

    .PARAMETER PrivateKey
        The private key in PEM format (unencrypted), as a SecureString. Only on vSphere
        API 8.0.3.0 or later.

    .PARAMETER NotifyServices
        Tell the host services to use the new certificate now (vSphere API 8.0.1.0 or
        later). Ignored, with RestartRequired = $true, on an older host.

    .OUTPUTS
        PSCustomObject: KeyProvisioned, Installed, ServicesNotified, RestartRequired.

    .EXAMPLE
        # Host-generated key (any version)
        Set-ESXiHostCertificate -Connection $c -Certificate (Get-Content esx01.cer -Raw)

    .EXAMPLE
        # Key made elsewhere (ESXi 8.0 U3 or later), no restart
        Set-ESXiHostCertificate -Connection $c -Certificate $sCertPem -PrivateKey $ssKeyPem -NotifyServices

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0

        History :
            1.0.0 - 2026-12-03 - Initial version
    #>
    Param(
        [Parameter(Position = 0)]
        [object]$Connection,

        [Parameter(Mandatory)]
        [object]$Certificate,

        [securestring]$PrivateKey,

        [switch]$NotifyServices
    )

    $oConnection = if ($Connection) { $Connection } else { $Global:ESXiAPI }
    if ($null -eq $oConnection) { throw "Set-ESXiHostCertificate : no ESXi connection. Use Connect-ESXiHost first." }

    $sCertificate = if ($Certificate -is [System.Security.Cryptography.X509Certificates.X509Certificate2]) {
        "-----BEGIN CERTIFICATE-----`n" + [Convert]::ToBase64String($Certificate.RawData, [System.Base64FormattingOptions]::InsertLineBreaks) + "`n-----END CERTIFICATE-----`n"
    } else {
        [string]$Certificate
    }
    if ($sCertificate -notmatch "-----BEGIN CERTIFICATE-----") { throw "Set-ESXiHostCertificate : the certificate must be in PEM format." }

    $oApiVersion = $null
    if (-not [version]::TryParse([string]$oConnection.About.apiVersion, [ref]$oApiVersion)) { $oApiVersion = [version]"0.0" }
    if ($PrivateKey -and ($oApiVersion -lt [version]"8.0.3")) {
        throw "The host $($oConnection.Address) (API $($oConnection.About.apiVersion)) cannot receive a private key: ProvisionServerPrivateKey needs vSphere API 8.0.3.0 (ESXi 8.0 Update 3). Have the host generate its key with New-ESXiCertificateSigningRequest instead."
    }

    $sManager = [System.Security.SecurityElement]::Escape((Get-ESXiCertificateManagerMoRef -Connection $oConnection))
    $hResult = [ordered]@{ KeyProvisioned = $false; Installed = $false; ServicesNotified = $false; RestartRequired = $true }

    # 1. Private key made elsewhere
    if ($PrivateKey) {
        $sKey = [System.Net.NetworkCredential]::new("", $PrivateKey).Password
        try {
            $null = $oConnection.CallSOAP(@"
    <ProvisionServerPrivateKey xmlns="urn:vim25">
      <_this type="HostCertificateManager">$sManager</_this>
      <key>$([System.Security.SecurityElement]::Escape($sKey))</key>
    </ProvisionServerPrivateKey>
"@, $true)
        } finally {
            $sKey = $null
        }
        $hResult.KeyProvisioned = $true
    }

    # 2. Certificate (checked by the host against the key)
    $null = $oConnection.CallSOAP(@"
    <InstallServerCertificate xmlns="urn:vim25">
      <_this type="HostCertificateManager">$sManager</_this>
      <cert>$([System.Security.SecurityElement]::Escape($sCertificate))</cert>
    </InstallServerCertificate>
"@, $true)
    $hResult.Installed = $true

    # 3. Host services take the new certificate into account now
    if ($NotifyServices -and ($oApiVersion -ge [version]"8.0.1")) {
        $null = $oConnection.CallSOAP(@"
    <NotifyAffectedServices xmlns="urn:vim25">
      <_this type="HostCertificateManager">$sManager</_this>
    </NotifyAffectedServices>
"@, $true)
        $hResult.ServicesNotified = $true
        $hResult.RestartRequired = $false
    }

    return [pscustomobject]$hResult
}
