function Connect-ESXiHost {
    <#
    .SYNOPSIS
        Opens a session on a standalone ESXi host through its SOAP API.

    .DESCRIPTION
        Logs in to the vSphere Web Services API of an ESXi host that no vCenter
        manages. The returned object carries the session cookie and the managed
        object references the host announced, plus two methods used by every
        Get-ESXi* function:

          CallSOAP($Body)                          - one request, with a single
                                                     retry after a re-login when the
                                                     session has expired
          GetProperties($Type, $MoRefs, $PathSet)  - RetrieveProperties, returned as
                                                     one hashtable per object

        Why SOAP: a standalone host serves neither /api/vcenter (vSphere Automation)
        nor /sdk/vim25 (VI/JSON). Both belong to vCenter, and pointing them at a host
        answers 404 or 500. The Web Services API at /sdk is what the host itself
        offers, and what its own Host Client uses.

    .PARAMETER Address
        Name or IP address of the ESXi host.

    .PARAMETER Port
        HTTPS port. Defaults to 443.

    .PARAMETER Credential
        A local account of the host, root or a read-only account.

    .PARAMETER Username
        Login, when no PSCredential is used.

    .PARAMETER Password
        Password as a SecureString, when no PSCredential is used.

    .PARAMETER IgnoreSSLError
        Disables certificate validation. A standalone host usually keeps its
        self-signed certificate.

    .PARAMETER GlobalVar
        Stores the connection in $Global:ESXiAPI as well.

    .EXAMPLE
        $oHost = Connect-ESXiHost -Address "esx-dmz-01.stago.grp" -Credential $cred -IgnoreSSLError

    .EXAMPLE
        Connect-ESXiHost -Address 10.1.2.3 -Credential $cred -IgnoreSSLError -GlobalVar
        $Global:ESXiAPI.About.fullName

    .OUTPUTS
        PSCustomObject (ESXi.Connection)

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0

        History :
            1.0.0 - 2026-09-28 - Initial version
    #>
    [CmdletBinding(DefaultParameterSetName = "credential")]
    Param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Address,

        [Parameter(Position = 1)]
        [int]$Port = 443,

        [Parameter(Mandatory, ParameterSetName = "credential")]
        [pscredential]$Credential,

        [Parameter(Mandatory, ParameterSetName = "userpasswd")]
        [string]$Username,

        [Parameter(Mandatory, ParameterSetName = "userpasswd")]
        [securestring]$Password,

        [switch]$IgnoreSSLError,

        [switch]$GlobalVar
    )

    $sUsername, $secPassword = if ($PSCmdlet.ParameterSetName -eq "credential") {
        $Credential.UserName, $Credential.Password
    } else {
        $Username, $Password
    }

    if ($IgnoreSSLError) {
        Invoke-IgnoreSSL
    }

    $oConnection = [pscustomobject]@{
        PSTypeName      = "ESXi.Connection"
        Address         = $Address
        Port            = $Port
        Uri             = "https://$($Address):$Port/sdk"
        Username        = $sUsername
        Password        = $secPassword
        WebSession      = New-Object Microsoft.PowerShell.Commands.WebRequestSession
        ServiceContent  = $null
        About           = $null
        # Filled from the service content rather than assumed: a standalone host
        # answers "ha-property-collector" and "ha-sessionmgr", a host that a vCenter
        # once managed can answer something else.
        PropertyCollector = "ha-property-collector"
        SessionManager    = "ha-sessionmgr"
        RootFolder        = "ha-folder-root"
        HostMoRef         = "ha-host"
        IgnoreSSLError    = [bool]$IgnoreSSLError
        ConnectedAt       = $null
    }

    $oConnection | Add-Member -MemberType ScriptMethod -Name "Reconnect" -Value {
        if ($this.IgnoreSSLError) { Invoke-IgnoreSSL }
        # A fresh cookie jar: reusing the expired one makes the host answer with the
        # same NotAuthenticated fault.
        $this.WebSession = New-Object Microsoft.PowerShell.Commands.WebRequestSession

        $xService = Invoke-ESXiSoapRequest -Uri $this.Uri -WebSession $this.WebSession -Body @"
    <RetrieveServiceContent xmlns="urn:vim25">
      <_this type="ServiceInstance">ServiceInstance</_this>
    </RetrieveServiceContent>
"@
        $oServiceContent = $xService.Envelope.Body.RetrieveServiceContentResponse.returnval
        $this.ServiceContent = $oServiceContent
        $this.About          = $oServiceContent.about
        if ($oServiceContent.propertyCollector."#text") { $this.PropertyCollector = $oServiceContent.propertyCollector."#text" }
        if ($oServiceContent.sessionManager."#text")    { $this.SessionManager    = $oServiceContent.sessionManager."#text" }
        if ($oServiceContent.rootFolder."#text")        { $this.RootFolder        = $oServiceContent.rootFolder."#text" }

        $sPlainPassword = [System.Net.NetworkCredential]::new("", $this.Password).Password
        # Escaped, not interpolated: a password holding & or < would otherwise break
        # the envelope and come back as a parsing fault instead of a wrong password.
        $sLoginBody = @"
    <Login xmlns="urn:vim25">
      <_this type="SessionManager">$([System.Security.SecurityElement]::Escape($this.SessionManager))</_this>
      <userName>$([System.Security.SecurityElement]::Escape($this.Username))</userName>
      <password>$([System.Security.SecurityElement]::Escape($sPlainPassword))</password>
    </Login>
"@
        $null = Invoke-ESXiSoapRequest -Uri $this.Uri -WebSession $this.WebSession -Body $sLoginBody
        $this.ConnectedAt = Get-Date
    }

    $oConnection | Add-Member -MemberType ScriptMethod -Name "CallSOAP" -Value {
        Param(
            [string]$Body,
            [bool]$AllowReconnect = $true
        )
        if ($this.IgnoreSSLError) { Invoke-IgnoreSSL }
        try {
            return (Invoke-ESXiSoapRequest -Uri $this.Uri -WebSession $this.WebSession -Body $Body)
        } catch {
            # The host drops idle sessions after 30 minutes by default, which a long
            # inventory run does hit. Any other fault is the caller's business.
            if ($AllowReconnect -and ("$($_.Exception.Message)" -match "NotAuthenticated|The session is not authenticated")) {
                $this.Reconnect()
                return (Invoke-ESXiSoapRequest -Uri $this.Uri -WebSession $this.WebSession -Body $Body)
            }
            throw
        }
    }

    $oConnection | Add-Member -MemberType ScriptMethod -Name "GetProperties" -Value {
        Param(
            [string]$Type,
            [string[]]$MoRef,
            [string[]]$PathSet
        )
        $aObjects = @($MoRef | Where-Object { $_ })
        if ($aObjects.Count -eq 0) { return @() }

        $sPropSet = (@($PathSet | ForEach-Object { "<pathSet>$([System.Security.SecurityElement]::Escape($_))</pathSet>" }) -join "`n        ")
        $sObjSet  = (@($aObjects | ForEach-Object {
            "<objectSet><obj type=`"$([System.Security.SecurityElement]::Escape($Type))`">$([System.Security.SecurityElement]::Escape($_))</obj><skip>false</skip></objectSet>"
        }) -join "`n      ")

        # RetrieveProperties, not RetrievePropertiesEx: the inventory of a standalone
        # host is small enough that paging brings nothing, and the older call returns
        # everything in one answer.
        $xResult = $this.CallSOAP(@"
    <RetrieveProperties xmlns="urn:vim25">
      <_this type="PropertyCollector">$([System.Security.SecurityElement]::Escape($this.PropertyCollector))</_this>
      <specSet>
        <propSet><type>$([System.Security.SecurityElement]::Escape($Type))</type><all>false</all>
        $sPropSet
        </propSet>
        $sObjSet
      </specSet>
    </RetrieveProperties>
"@, $true)

        $aResult = @()
        foreach ($oObjectContent in @($xResult.Envelope.Body.RetrievePropertiesResponse.returnval)) {
            if ($null -eq $oObjectContent) { continue }
            $hProperties = @{}
            foreach ($oProp in @($oObjectContent.propSet)) {
                if ($null -eq $oProp) { continue }
                # A simple value arrives as text, a structure as an element: both are
                # kept as they are, and each Get-ESXi* function reads what it needs.
                $hProperties[[string]$oProp.name] = $(if ($oProp.val -is [string]) { $oProp.val } elseif ($null -ne $oProp.val."#text") { $oProp.val."#text" } else { $oProp.val })
            }
            $aResult += [pscustomobject]@{
                MoRef      = [string]$oObjectContent.obj."#text"
                Type       = [string]$oObjectContent.obj.type
                Properties = $hProperties
            }
        }
        return $aResult
    }

    # Opens the session now, so a wrong password or an unreachable host fails here
    # rather than on the first inventory call.
    $oConnection.Reconnect()

    Write-Verbose "Connected to $Address : $($oConnection.About.fullName) (apiType $($oConnection.About.apiType))"
    if ($GlobalVar) { $Global:ESXiAPI = $oConnection }
    return $oConnection
}
