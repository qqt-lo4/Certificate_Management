function New-NameshieldSession {
    <#
    .SYNOPSIS
        Creates an in-memory session for the Nameshield API.

    .DESCRIPTION
        Stores the API base URI, the API token (as a SecureString) and the request timeout.
        No request is sent: the token is only checked by the first API call.

    .PARAMETER Token
        Nameshield API token, generated from the Nameshield account (Bearer token).

    .PARAMETER Environment
        OTE (test environment, default) or Production.

    .PARAMETER TimeoutSeconds
        Timeout of each API request. Default: 30.

    .OUTPUTS
        PSCustomObject (Nameshield.Session) with Environment, BaseUri, Token and TimeoutSeconds.

    .EXAMPLE
        $session = New-NameshieldSession -Token (Read-Host -AsSecureString 'Nameshield API token')
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Mandatory)]
        [System.Security.SecureString]$Token,

        [ValidateSet('OTE', 'Production')]
        [string]$Environment = 'OTE',

        [ValidateRange(1, 300)]
        [int]$TimeoutSeconds = 30
    )

    $sBaseUri = if ($Environment -eq 'Production') { 'https://api.nameshield.net' } else { 'https://ote-api.nameshield.net' }
    return [PSCustomObject]@{
        PSTypeName     = 'Nameshield.Session'
        Environment    = $Environment
        BaseUri        = $sBaseUri
        Token          = $Token
        TimeoutSeconds = $TimeoutSeconds
    }
}
