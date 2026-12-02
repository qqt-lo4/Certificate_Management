function Wait-NameshieldCertificateOrder {
    <#
    .SYNOPSIS
        Waits until a Nameshield order delivers its certificate.

    .DESCRIPTION
        Polls the order until its X.509 certificate is available, then returns the order.
        DNS validation tokens (dcv) are shown once as a warning: they must be published
        for the order to progress. Nameshield allows 600 requests per 5 minutes per token.

    .PARAMETER Session
        Session created by New-NameshieldSession.

    .PARAMETER OrderId
        Identifier returned by New-NameshieldCertificateOrder.

    .PARAMETER TimeoutMinutes
        Maximum wait. Default: 60.

    .PARAMETER IntervalSeconds
        Delay between polls. Default: 60.

    .PARAMETER OutPath
        Writes the delivered certificate (PEM) to this file, e.g. for certreq -accept.

    .OUTPUTS
        The JSON:API order resource with status, dcv, x509, cacert_inter, cacert_root and pem attributes.

    .EXAMPLE
        $order = New-NameshieldCertificateOrder -Session $session -Csr $csr -ProductId 1
        Wait-NameshieldCertificateOrder -Session $session -OrderId $order.id -OutPath C:\Temp\test.cer
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Mandatory)]
        [object]$Session,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$OrderId,

        [ValidateRange(1, 10080)]
        [int]$TimeoutMinutes = 60,

        [ValidateRange(5, 3600)]
        [int]$IntervalSeconds = 60,

        [string]$OutPath
    )

    $dDeadline = (Get-Date).AddMinutes($TimeoutMinutes)
    $hFields = @{ order = 'status', 'common_name', 'dcv', 'x509', 'cacert_inter', 'cacert_root', 'pem' }
    $sShownDcv = $null
    while ($true) {
        $oOrder = Get-NameshieldCertificateResource -Session $Session -Resource orders -Id $OrderId -Fields $hFields
        $oAttributes = $oOrder.attributes
        Write-Verbose "Nameshield order $OrderId status: $($oAttributes.status)"

        if ($oAttributes.dcv) {
            $sDcv = $oAttributes.dcv | ConvertTo-Json -Depth 10 -Compress
            if ($sDcv -ne $sShownDcv) {
                Write-Warning "Nameshield order $OrderId awaits DNS validation: $sDcv"
                $sShownDcv = $sDcv
            }
        }

        if ($oAttributes.x509) {
            if ($OutPath) {
                $sPem = if ($oAttributes.pem) { $oAttributes.pem } else { $oAttributes.x509 }
                [System.IO.File]::WriteAllText($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutPath), $sPem)
            }
            return $oOrder
        }

        if ((Get-Date).AddSeconds($IntervalSeconds) -gt $dDeadline) {
            throw "Nameshield order $OrderId was not delivered within $TimeoutMinutes minute(s) (last status: $($oAttributes.status))."
        }
        Start-Sleep -Seconds $IntervalSeconds
    }
}
