# PSSomeNameshieldThings

PowerShell utilities for the Nameshield Certificates API (`ssl/v2`).

## Requirements

- PowerShell 5.1 or later
- A Nameshield account with API access and an API token (Bearer)

## Environments

| Environment | Base URI |
|---|---|
| OTE (test, default) | `https://ote-api.nameshield.net` |
| Production | `https://api.nameshield.net` |

## Functions

| Function | Description |
|---|---|
| `New-NameshieldSession` | Creates an in-memory session (environment, token as SecureString, timeout) |
| `Invoke-NameshieldApi` | Sends an authenticated request; reports Nameshield errors and rate limiting |
| `Get-NameshieldCertificateResource` | Reads a Certificates API resource by Id, or a whole list (pagination, filter, search, fields) |
| `New-NameshieldCertificateOrder` | Orders a certificate from a CSR (`POST ssl/v2/orders`); confirmation required in Production, `-WhatIf` supported |
| `Wait-NameshieldCertificateOrder` | Polls an order until the certificate is delivered, shows DNS validation tokens, optionally saves the PEM |

The token is only sent to the session host over HTTPS, including when following pagination links.
The API allows 600 requests per 5 minutes per token.

```powershell
$session = New-NameshieldSession -Token (Read-Host -AsSecureString 'Nameshield API token') -Environment OTE
Get-NameshieldCertificateResource -Session $session -Resource certificates -Filter @{ status = 'valid' }
Get-NameshieldCertificateResource -Session $session -Resource certificates -Id 'ABC012'
```

Ordering a certificate (the private key stays in the local machine store created by `New-CSR`):

```powershell
Get-NameshieldCertificateResource -Session $session -Resource products        # product Id and durations
Get-NameshieldCertificateResource -Session $session -Resource contacts
$csr = New-CSR -CommonName 'test.example.com' -SANdns 'test.example.com'
$order = New-NameshieldCertificateOrder -Session $session -Csr $csr -ProductId '1' -Duration '1 year' `
    -SubjectAlternativeName 'test.example.com' -AdminContactId 'ABC012' -TechContactId 'ABC012'
Wait-NameshieldCertificateOrder -Session $session -OrderId $order.id -OutPath C:\Temp\test.cer
certreq -accept C:\Temp\test.cer
```

The order body follows the documented order resource; product specific attributes can be added
with `-AdditionalAttributes`. Use `-WhatIf -Verbose` to review the request before sending it.

API documentation: https://docs.nameshield.net/docs/certificates-api/introduction
