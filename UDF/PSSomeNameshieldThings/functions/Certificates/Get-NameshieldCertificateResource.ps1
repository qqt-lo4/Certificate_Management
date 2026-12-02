function Get-NameshieldCertificateResource {
    <#
    .SYNOPSIS
        Reads resources of the Nameshield Certificates API (ssl/v2).

    .DESCRIPTION
        Returns one resource by Id, or every resource of a list endpoint by following the
        JSON:API pagination links. Filter and Search map to the JSON:API 'filter[field]'
        and 'search[field]' query parameters; multiple filter values are comma separated.

    .PARAMETER Session
        Session created by New-NameshieldSession.

    .PARAMETER Resource
        Resource collection, e.g. certificates, orders, products, organizations, contacts.

    .PARAMETER Id
        Identifier of a single resource.

    .PARAMETER Filter
        Hashtable of field = value(s), e.g. @{ status = 'expired', 'revoked' }.

    .PARAMETER Search
        Hashtable of field = text, matched as a substring, e.g. @{ validity_end = '2026-12' }.

    .PARAMETER Fields
        Fields to return for the resource type, e.g. @{ certificate = 'status', 'x509' }.

    .PARAMETER PageSize
        Page size used for list requests. Default: 100.

    .OUTPUTS
        JSON:API resource objects (type, id, attributes, relationships, links).

    .EXAMPLE
        Get-NameshieldCertificateResource -Session $session -Resource certificates -Filter @{ status = 'valid' }
    #>
    [CmdletBinding(DefaultParameterSetName = 'List')]
    Param(
        [Parameter(Mandatory)]
        [object]$Session,

        [Parameter(Mandatory)]
        [ValidatePattern('^[a-z_]+$')]
        [string]$Resource,

        [Parameter(Mandatory, ParameterSetName = 'Single')]
        [ValidateNotNullOrEmpty()]
        [string]$Id,

        [Parameter(ParameterSetName = 'List')]
        [hashtable]$Filter,

        [Parameter(ParameterSetName = 'List')]
        [hashtable]$Search,

        [hashtable]$Fields,

        [Parameter(ParameterSetName = 'List')]
        [ValidateRange(1, 1000)]
        [int]$PageSize = 100
    )

    $hQuery = [ordered]@{}
    if ($Fields) { foreach ($sType in $Fields.Keys) { $hQuery["fields[$sType]"] = @($Fields[$sType]) -join ',' } }

    if ($PSCmdlet.ParameterSetName -eq 'Single') {
        $oResponse = Invoke-NameshieldApi -Session $Session -Path "ssl/v2/$Resource/$([Uri]::EscapeDataString($Id))" -Query $hQuery
        return $oResponse.data
    }

    if ($Filter) { foreach ($sField in $Filter.Keys) { $hQuery["filter[$sField]"] = @($Filter[$sField]) -join ',' } }
    if ($Search) { foreach ($sField in $Search.Keys) { $hQuery["search[$sField]"] = [string]$Search[$sField] } }
    $hQuery['page[size]'] = $PageSize
    $hQuery['page[number]'] = 1

    Invoke-NameshieldApi -Session $Session -Path "ssl/v2/$Resource" -Query $hQuery -AllPages
}
