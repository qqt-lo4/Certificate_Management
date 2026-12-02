function Invoke-NameshieldApi {
    <#
    .SYNOPSIS
        Sends an authenticated request to the Nameshield API.

    .DESCRIPTION
        Builds the request URI from a relative path and query parameters (JSON:API style
        keys such as 'filter[status]' are supported), adds the Bearer token and returns the
        parsed JSON response. Nameshield error lists and rate limiting (HTTP 429 with
        Retry-After) are turned into explicit exceptions.

    .PARAMETER Session
        Session created by New-NameshieldSession.

    .PARAMETER Path
        Path relative to the API base URI, e.g. 'ssl/v2/certificates'.

    .PARAMETER Uri
        Absolute URI, e.g. a pagination link. It must target the session host.

    .PARAMETER Query
        Query parameters. Keys and values are URL-encoded.

    .PARAMETER Method
        HTTP method. Default: GET.

    .PARAMETER Body
        Object serialized as JSON for POST, PATCH and PUT requests.

    .PARAMETER ContentType
        Body media type. Default: application/vnd.api+json (Certificates API).

    .PARAMETER AllPages
        Follows the JSON:API 'links.next' pagination links and returns the 'data' items of
        every page instead of the raw response (meta and included are then not returned).

    .OUTPUTS
        The parsed JSON response, or the data items of every page with -AllPages.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Path')]
    Param(
        [Parameter(Mandatory)]
        [object]$Session,

        [Parameter(Mandatory, ParameterSetName = 'Path')]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory, ParameterSetName = 'Uri')]
        [uri]$Uri,

        [Parameter(ParameterSetName = 'Path')]
        [System.Collections.IDictionary]$Query,

        [ValidateSet('GET', 'POST', 'PATCH', 'PUT', 'DELETE')]
        [string]$Method = 'GET',

        [object]$Body,

        [string]$ContentType = 'application/vnd.api+json',

        [switch]$AllPages
    )

    if ($AllPages) {
        $hPageParams = @{}
        foreach ($sKey in $PSBoundParameters.Keys) { if ($sKey -ne 'AllPages') { $hPageParams[$sKey] = $PSBoundParameters[$sKey] } }
        $oResponse = Invoke-NameshieldApi @hPageParams
        $hSeenPages = @{}
        while ($true) {
            foreach ($oItem in @($oResponse.data)) { if ($oItem) { $oItem } }
            $sNext = $oResponse.links.next
            if (-not $sNext -or $hSeenPages.ContainsKey($sNext)) { return }
            $hSeenPages[$sNext] = $true
            $oResponse = Invoke-NameshieldApi -Session $Session -Uri $sNext -Method $Method
        }
    }

    $oBaseUri = [uri]$Session.BaseUri
    if ($PSCmdlet.ParameterSetName -eq 'Uri') {
        if (-not $Uri.IsAbsoluteUri -or $Uri.Scheme -ne 'https' -or $Uri.Host -ne $oBaseUri.Host) {
            throw "Refusing to send the Nameshield token to '$Uri': only $($oBaseUri.Host) over HTTPS is allowed."
        }
        $sUri = $Uri.AbsoluteUri
    } else {
        $sUri = "$($Session.BaseUri)/$($Path.TrimStart('/'))"
        if ($Query -and $Query.Count -gt 0) {
            $aQueryItems = foreach ($sKey in $Query.Keys) {
                '{0}={1}' -f [Uri]::EscapeDataString([string]$sKey), [Uri]::EscapeDataString([string]$Query[$sKey])
            }
            $sUri += '?' + ($aQueryItems -join '&')
        }
    }

    # Windows PowerShell 5.1 may not offer TLS 1.2 by default
    if (-not ([System.Net.ServicePointManager]::SecurityProtocol -band [System.Net.SecurityProtocolType]::Tls12)) {
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
    }

    $pToken = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($Session.Token)
    try {
        $hParams = @{
            Uri             = $sUri
            Method          = $Method
            Headers         = @{
                Authorization = 'Bearer ' + [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($pToken)
                Accept        = 'application/vnd.api+json, application/json'
            }
            TimeoutSec      = $Session.TimeoutSeconds
            UseBasicParsing = $true
            ErrorAction     = 'Stop'
        }
        if ($null -ne $Body) {
            $hParams.ContentType = $ContentType
            $hParams.Body = [System.Text.Encoding]::UTF8.GetBytes(($Body | ConvertTo-Json -Depth 20 -Compress))
        }
        return Invoke-RestMethod @hParams
    } catch {
        $oResponse = $_.Exception.Response
        if (-not $oResponse) { throw "Nameshield request $Method $sUri failed: $($_.Exception.Message)" }

        $iStatus = [int]$oResponse.StatusCode
        $sContent = $_.ErrorDetails.Message
        if (-not $sContent -and $oResponse -is [System.Net.HttpWebResponse]) {
            try {
                $oReader = New-Object System.IO.StreamReader($oResponse.GetResponseStream())
                try { $sContent = $oReader.ReadToEnd() } finally { $oReader.Dispose() }
            } catch {
                Write-Verbose "Could not read the Nameshield error response: $_"
            }
        }

        $sDetails = $sContent
        try {
            $oError = $sContent | ConvertFrom-Json -ErrorAction Stop
            if ($oError.errors) {
                $sDetails = (@($oError.errors) | ForEach-Object {
                    $oItem = $_
                    $aParts = @(foreach ($sName in 'status', 'code', 'title', 'message', 'detail') { if ($oItem.$sName) { [string]$oItem.$sName } })
                    if ($oItem.source) { $aParts += 'source: ' + ($oItem.source | ConvertTo-Json -Compress) }
                    if ($aParts.Count -gt 0) { $aParts -join ' - ' } else { $oItem | ConvertTo-Json -Depth 5 -Compress }
                }) -join '; '
            } elseif ($oError.message) {
                $sDetails = $oError.message
            }
        } catch {
            Write-Verbose "The Nameshield error response is not JSON."
        }

        if ($iStatus -eq 429) {
            $sRetryAfter = $oResponse.Headers['Retry-After']
            if (-not $sRetryAfter -and $oResponse.Headers.RetryAfter) { $sRetryAfter = $oResponse.Headers.RetryAfter.Delta.TotalSeconds }
            throw "Nameshield rate limit reached (600 requests per 5 minutes per token). Retry after $sRetryAfter seconds."
        }
        throw "Nameshield request $Method $sUri failed (HTTP $iStatus): $sDetails"
    } finally {
        [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pToken)
    }
}
