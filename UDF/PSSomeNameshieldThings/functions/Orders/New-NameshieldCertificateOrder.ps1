function New-NameshieldCertificateOrder {
    <#
    .SYNOPSIS
        Orders a new certificate from Nameshield (Certificates API ssl/v2).

    .DESCRIPTION
        Sends a JSON:API 'order' resource to POST ssl/v2/orders, built from a PKCS#10 CSR,
        a product and optionally an organization and contacts. The body follows the
        documented order resource (attributes csr, common_name, sans, duration,
        order_reference; relationships product, organization, contacts with
        meta.contact_type). AdditionalAttributes adds or overrides attributes required
        by a specific product.

        Ordering in Production may be invoiced: a confirmation is requested unless -Force
        is used. -WhatIf shows the request body without sending it.

    .PARAMETER Session
        Session created by New-NameshieldSession.

    .PARAMETER Csr
        PEM encoded PKCS#10 request, e.g. the output of New-CSR or Get-Content -Raw.

    .PARAMETER ProductId
        Product identifier, see Get-NameshieldCertificateResource -Resource products.

    .PARAMETER Action
        Order action. Default: create. Other actions (e.g. renew, reissue) require CertificateId.

    .PARAMETER CertificateId
        Existing certificate to renew or reissue.

    .PARAMETER CommonName
        Common name to order. Default: taken from the CSR by Nameshield.

    .PARAMETER SubjectAlternativeName
        DNS names to order as SANs.

    .PARAMETER Duration
        Order duration as listed by the product, e.g. '1 year'.

    .PARAMETER OrganizationId
        Organization identifier (OV/EV products), see -Resource organizations.

    .PARAMETER AdminContactId
        Administrative contact identifier, see -Resource contacts.

    .PARAMETER TechContactId
        Technical contact identifier.

    .PARAMETER OrderReference
        Purchase order or analytical account reference.

    .PARAMETER AdditionalAttributes
        Extra order attributes, merged last.

    .PARAMETER Force
        Skips the Production confirmation.

    .OUTPUTS
        The created JSON:API order resource.

    .EXAMPLE
        $csr = New-CSR -CommonName 'test.example.com' -SANdns 'test.example.com'
        New-NameshieldCertificateOrder -Session $session -Csr $csr -ProductId 1 -Duration '1 year' -SubjectAlternativeName 'test.example.com'
    #>
    [CmdletBinding(SupportsShouldProcess)]
    Param(
        [Parameter(Mandatory)]
        [object]$Session,

        [Parameter(Mandatory)]
        [ValidatePattern('-----BEGIN (NEW )?CERTIFICATE REQUEST-----')]
        [string]$Csr,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ProductId,

        [ValidateNotNullOrEmpty()]
        [string]$Action = 'create',

        [string]$CertificateId,

        [string]$CommonName,

        [string[]]$SubjectAlternativeName,

        [string]$Duration,

        [string]$OrganizationId,

        [string]$AdminContactId,

        [string]$TechContactId,

        [string]$OrderReference,

        [hashtable]$AdditionalAttributes,

        [switch]$Force
    )

    if ($Action -ne 'create' -and -not $CertificateId) { throw "The '$Action' order action requires -CertificateId." }

    $hAttributes = [ordered]@{ action = $Action; csr = $Csr.Trim() }
    if ($CommonName) { $hAttributes.common_name = $CommonName }
    if ($SubjectAlternativeName) { $hAttributes.sans = @($SubjectAlternativeName) }
    if ($Duration) { $hAttributes.duration = $Duration }
    if ($OrderReference) { $hAttributes.order_reference = $OrderReference }
    if ($AdditionalAttributes) { foreach ($sKey in $AdditionalAttributes.Keys) { $hAttributes[$sKey] = $AdditionalAttributes[$sKey] } }

    $hRelationships = [ordered]@{ product = @{ data = @{ type = 'product'; id = $ProductId } } }
    if ($OrganizationId) { $hRelationships.organization = @{ data = @{ type = 'organization'; id = $OrganizationId } } }
    if ($CertificateId) { $hRelationships.certificate = @{ data = @{ type = 'certificate'; id = $CertificateId } } }
    $aContacts = @(
        if ($AdminContactId) { @{ type = 'contact'; id = $AdminContactId; meta = @{ contact_type = 'admin' } } }
        if ($TechContactId) { @{ type = 'contact'; id = $TechContactId; meta = @{ contact_type = 'tech' } } }
    )
    if ($aContacts.Count -gt 0) { $hRelationships.contacts = @{ data = $aContacts } }

    $hBody = @{ data = [ordered]@{ type = 'order'; attributes = $hAttributes; relationships = $hRelationships } }

    $sTarget = "$($Session.Environment) - product $ProductId" + $(if ($CommonName) { ", $CommonName" } else { '' })
    Write-Verbose ("Nameshield order body: " + ($hBody | ConvertTo-Json -Depth 20))
    if (-not $PSCmdlet.ShouldProcess($sTarget, 'Order Nameshield certificate')) { return }
    if ($Session.Environment -eq 'Production' -and -not $Force -and
        -not $PSCmdlet.ShouldContinue("This Production order may be invoiced. Continue?", "Nameshield certificate order ($sTarget)")) {
        return
    }

    $oResponse = Invoke-NameshieldApi -Session $Session -Path 'ssl/v2/orders' -Method POST -Body $hBody
    return $oResponse.data
}
