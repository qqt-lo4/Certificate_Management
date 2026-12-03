function Invoke-ESXiSoapRequest {
    <#
    .SYNOPSIS
        Sends one vSphere Web Services (SOAP) request to an ESXi host.

    .DESCRIPTION
        A standalone ESXi host serves neither the vSphere Automation REST API
        (/api/vcenter/...) nor the VI/JSON API (/sdk/vim25/...): both are vCenter
        services. What it does serve, and has served since the beginning, is the
        vSphere Web Services API at /sdk, in SOAP. This function is the single place
        where that protocol is spoken; every other ESXi function builds a body and
        hands it over.

        The body is the method element only, for instance:

            <RetrieveServiceContent xmlns="urn:vim25">
              <_this type="ServiceInstance">ServiceInstance</_this>
            </RetrieveServiceContent>

        The envelope, the headers and the session cookie are added here.

    .PARAMETER Connection
        An ESXi connection object returned by Connect-ESXiHost. Not needed for the
        login itself, which passes -Uri and -WebSession directly.

    .PARAMETER Body
        The SOAP body fragment, as a string.

    .PARAMETER Uri
        The /sdk endpoint. Taken from the connection when it is not given.

    .PARAMETER WebSession
        The session holding the vmware_soap_session cookie. Taken from the
        connection when it is not given.

    .OUTPUTS
        [xml] the SOAP response.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0

        History :
            1.0.0 - 2026-09-28 - Initial version
    #>
    [CmdletBinding()]
    Param(
        [Parameter()]
        [object]$Connection,

        [Parameter(Mandatory)]
        [string]$Body,

        [Parameter()]
        [string]$Uri,

        [Parameter()]
        [Microsoft.PowerShell.Commands.WebRequestSession]$WebSession
    )

    if (-not $Uri)        { $Uri = $Connection.Uri }
    if (-not $WebSession) { $WebSession = $Connection.WebSession }
    if (-not $Uri) { throw "Invoke-ESXiSoapRequest : no endpoint. Pass -Uri or a connection from Connect-ESXiHost." }

    $sEnvelope = @"
<?xml version="1.0" encoding="UTF-8"?>
<soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/" xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
  <soapenv:Body>
$Body
  </soapenv:Body>
</soapenv:Envelope>
"@

    $hRequest = @{
        Uri         = $Uri
        Method      = "POST"
        # Sent as UTF-8 bytes: Windows PowerShell would otherwise encode the string
        # as ISO-8859-1 and corrupt any accent in a VM name or a password.
        Body        = [System.Text.Encoding]::UTF8.GetBytes($sEnvelope)
        ContentType = "text/xml; charset=utf-8"
        Headers     = @{ "SOAPAction" = "urn:vim25" }
        WebSession  = $WebSession
        UseBasicParsing = $true
    }

    try {
        $oResponse = Invoke-WebRequest @hRequest
        $sContent  = $oResponse.Content
    } catch {
        # A SOAP fault comes back as HTTP 500 with the reason in the body, so the
        # body is worth more than the status line.
        $sContent = ""
        if ($_.ErrorDetails.Message) {
            $sContent = $_.ErrorDetails.Message
        } elseif ($_.Exception.Response) {
            try {
                $oStream = $_.Exception.Response.GetResponseStream()
                $oReader = New-Object System.IO.StreamReader($oStream)
                $sContent = $oReader.ReadToEnd()
                $oReader.Close()
            } catch {}
        }
        if (-not $sContent) { throw "ESXi SOAP call failed on $Uri : $($_.Exception.Message)" }
    }

    $xResponse = $null
    try {
        $xResponse = [xml]$sContent
    } catch {
        throw "ESXi SOAP call on $Uri returned something that is not XML: $($sContent.Substring(0, [Math]::Min(200, $sContent.Length)))"
    }

    $oFault = $xResponse.Envelope.Body.Fault
    if ($oFault) {
        # faultstring is the sentence a human can act on; the detail element names
        # the vim fault type, which is what tells NotAuthenticated apart from the
        # rest and lets the caller reconnect.
        $sFaultType = ""
        if ($oFault.detail) {
            $sFaultType = @($oFault.detail.ChildNodes | ForEach-Object { $_.LocalName }) -join ", "
        }
        $sFaultMessage = "ESXi SOAP fault on $Uri : $($oFault.faultstring)"
        if ($sFaultType) { $sFaultMessage += " [$sFaultType]" }
        throw $sFaultMessage
    }

    return $xResponse
}
