function Connect-VCenterAPI {
    <#
    .SYNOPSIS
        Connects to the VMware vCenter REST API and creates a session object.

    .DESCRIPTION
        Authenticates to a vCenter server via the vSphere REST API session endpoint.
        Returns a connection object with CallAPI(), CallAPIWithDetails(), CallAllPagesAPI(),
        and Reconnect() methods.
        URL parameters (e.g. {vm}) are automatically replaced when found in the endpoint string.

    .PARAMETER Address
        The IP address or hostname of the vCenter server.

    .PARAMETER Port
        The port number for the API (typically 443).

    .PARAMETER Username
        The username for authentication (used with Password parameter set).

    .PARAMETER Password
        The password as a SecureString (used with Username parameter set).

    .PARAMETER Credential
        A PSCredential object for authentication (alternative to Username/Password).

    .PARAMETER IgnoreSSLError
        When specified, disables SSL certificate validation.

    .PARAMETER GlobalVar
        When specified, stores the connection object in $Global:VCenterAPI.

    .OUTPUTS
        PSObject. A connection object with API calling methods.

    .EXAMPLE
        $vc = Connect-VCenterAPI -Address "vcenter.lab.local" -Port 443 -Username "administrator@vsphere.local" -Password $secPwd -IgnoreSSLError

    .EXAMPLE
        Connect-VCenterAPI -Address "vcenter.lab.local" -Port 443 -Credential $cred -GlobalVar

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
        Requires: vCenter 6.5+ (vSphere REST API)
    #>
    Param(
        [Parameter(Position = 0)]
        [string]$Address,
        [Parameter(Position = 1)]
        [int]$Port = 443,
        [Parameter(Position = 2, ParameterSetName = "userpasswd")]
        [string]$Username,
        [Parameter(Position = 3, ParameterSetName = "userpasswd")]
        [securestring]$Password,
        [Parameter(Position = 2, ParameterSetName = "credential")]
        [pscredential]$Credential,
        [switch]$IgnoreSSLError,
        [switch]$GlobalVar
    )

    # Resolve credentials
    $sUsername, $oPassword = if ($PSCmdlet.ParameterSetName -eq "credential") {
        $Credential.UserName, $Credential.Password
    } else {
        $Username, $Password
    }

    $BSTR = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($oPassword)
    $sPlainTextPassword = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($BSTR)

    if ($IgnoreSSLError) {
        Invoke-IgnoreSSL
    }

    # vSphere REST API uses Basic Auth to create the session
    $sBase64Auth = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("${sUsername}:${sPlainTextPassword}"))
    $hLoginHeaders = @{
        "Authorization" = "Basic $sBase64Auth"
        "Content-Type"  = "application/json"
    }

    $sBaseURL     = "https://$Address`:$Port/api/"
    $sSessionURL  = $sBaseURL + "session"

    $sSessionToken = Invoke-RestMethod -Uri $sSessionURL -Method POST -Headers $hLoginHeaders

    # Build the connection object
    $oResult = [pscustomobject]@{
        Address        = $Address
        Port           = $Port
        Username       = $sUsername
        Password       = $oPassword
        BaseURL        = $sBaseURL
        SessionToken   = $sSessionToken
        IgnoreSSLError = $IgnoreSSLError.IsPresent
        LatestTask     = ""
    }

    # --- Internal helper: resolves URL params and query string ---
    # For a given endpoint and arguments hashtable, replaces {key} tokens in the URL
    # with their matching values, and appends remaining keys as query string parameters.
    $oResult | Add-Member -MemberType ScriptMethod -Name "ResolveURL" -Value {
        Param(
            [string]$Endpoint,
            [hashtable]$Arguments = @{}
        )

        # Build the full URL
        $sUrl = if ($Endpoint -like "*://*") {
            $Endpoint
        } else {
            $this.BaseURL + $Endpoint
        }

        # Replace {key} tokens found in the URL, collect remaining keys for query string
        $hQueryParams = @{}
        foreach ($key in $Arguments.Keys) {
            if ($sUrl -like "*{$key}*") {
                $sUrl = $sUrl -replace "\{$key\}", $Arguments[$key]
            } else {
                $hQueryParams[$key] = $Arguments[$key]
            }
        }

        # Append remaining arguments as query string.
        # Arrays are expanded as repeated parameters: key=val1&key=val2
        if ($hQueryParams.Count -gt 0) {
            $aQueryParts = @()
            foreach ($key in $hQueryParams.Keys) {
                $value = $hQueryParams[$key]
                $sEncodedKey = [System.Uri]::EscapeDataString($key)
                if ($value -is [array]) {
                    foreach ($item in $value) {
                        $aQueryParts += "$sEncodedKey=$([System.Uri]::EscapeDataString($item.ToString()))"
                    }
                } else {
                    $aQueryParts += "$sEncodedKey=$([System.Uri]::EscapeDataString($value.ToString()))"
                }
            }
            $sUrl = "$sUrl`?$($aQueryParts -join '&')"
        }

        return $sUrl
    }

    # --- Reconnect method ---
    $oResult | Add-Member -MemberType ScriptMethod -Name "Reconnect" -Value {
        if ($this.IgnoreSSLError) { Invoke-IgnoreSSL }

        $BSTR = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($this.Password)
        $sPlainTextPassword = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($BSTR)
        $sBase64Auth = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("$($this.Username):${sPlainTextPassword}"))

        $hHeaders = @{
            "Authorization" = "Basic $sBase64Auth"
            "Content-Type"  = "application/json"
        }
        $this.SessionToken = Invoke-RestMethod -Uri ($this.BaseURL + "session") -Method POST -Headers $hHeaders
    }

    # --- CallAPIWithDetails method ---
    $oResult | Add-Member -MemberType ScriptMethod -Name "CallAPIWithDetails" -Value {
        Param(
            [string]$Endpoint,
            [string]$Method = "GET",
            [hashtable]$Arguments = @{},
            [hashtable]$Body = @{}
        )
        if ($this.IgnoreSSLError) { Invoke-IgnoreSSL }

        # Resolve URL: replace {key} tokens and append query string
        $sUrl = $this.ResolveURL($Endpoint, $Arguments)

        $hHeaders = @{
            "vmware-api-session-id" = $this.SessionToken
            "Content-Type"          = "application/json"
        }

        $hInvokeParams = @{
            Uri             = $sUrl
            Method          = $Method
            Headers         = $hHeaders
            UseBasicParsing = $true
        }
        # Attach body for write operations
        if ($Method -in @("POST", "PUT", "PATCH") -and $Body.Count -gt 0) {
            $hInvokeParams["Body"] = ($Body | ConvertTo-Json -Depth 10)
        }

        $oAPICall = try {
            Invoke-WebRequest @hInvokeParams
        } catch [System.Net.WebException] {
            $errorResponse = $_.Exception.Response
            if ($errorResponse.StatusCode.Value__ -eq 401) {
                # Session expired: reconnect and retry
                $this.Reconnect()
                $hInvokeParams["Headers"]["vmware-api-session-id"] = $this.SessionToken
                Invoke-WebRequest @hInvokeParams
            } else {
                throw
            }
        }

        $oResult = [pscustomobject]@{
            http   = $oAPICall
            json   = $oAPICall.Content | ConvertFrom-Json
            status = if ($oAPICall.StatusCode -eq 200) { "OK" } else { "Error" }
            url    = $sUrl
        }
        return $oResult
    }

    # --- CallAPI method ---
    $oResult | Add-Member -MemberType ScriptMethod -Name "CallAPI" -Value {
        Param(
            [string]$Endpoint,
            [string]$Method = "GET",
            [hashtable]$Arguments = @{},
            [hashtable]$Body = @{}
        )
        $result = $this.CallAPIWithDetails($Endpoint, $Method, $Arguments, $Body)
        if ($result.status -eq "OK") {
            return $result.json
        } else {
            throw [System.InvalidOperationException] "Error calling vCenter API: $Endpoint"
        }
    }

    if ($GlobalVar.IsPresent) {
        $Global:VCenterAPI = $oResult
    } else {
        return $oResult
    }
}