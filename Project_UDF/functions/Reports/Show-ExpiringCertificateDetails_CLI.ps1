function Show-ExpiringCertificateDetails_CLI {
    Param(
        [Parameter(Mandatory)]
        [object]$CertificateRecord,
        [string]$OpenSSLPath
    )
    $oCertificate = $CertificateRecord.Certificate
    $bHasCertificate = $oCertificate -is [System.Security.Cryptography.X509Certificates.X509Certificate2]
    if ($bHasCertificate) {
        Write-CertificateToHost -Certificate $oCertificate -SkipChainCheck
    } else {
        Write-Warning 'The certificate could not be loaded from the CA database.'
    }
    Write-Host '------------------------ PKI request / report ------------------------' -ForegroundColor Blue
    $CertificateRecord | Select-Object -Property @('CAName', 'RequestID', 'RequesterName', 'CertificateTemplate', 'SubmittedWhen', 'ResolvedWhen',
        'IssuedOn', 'CommonName', 'SAN', 'NotAfter', 'DaysRemaining', 'SerialNumber', 'CertificateHash', 'RevocationStatus', 'RevocationDetails') |
        Format-ListCustom -IgnoreEmptyProperties -PropertiesColor Green
    Write-Host ''

    $aActions = @()
    if ($bHasCertificate) {
        $aActions = @(
            [PSCustomObject]@{ Id = 'Renew'; Text = 'Renew this certificate (review the prefilled request)' }
            [PSCustomObject]@{ Id = 'CSR'; Text = 'Create only a CSR from this certificate' }
            [PSCustomObject]@{ Id = 'Windows'; Text = 'Open in the Windows certificate viewer' }
            [PSCustomObject]@{ Id = 'OpenSSL'; Text = 'Show the full details (OpenSSL)' }
        )
    }
    while ($true) {
        $oAction = Select-CLIDialogObjectInArray -Objects $aActions `
            -SelectedColumns @{ l = 'Action'; e = { $_.Text } } -SelectHeaderMessage 'What do you want to do?' `
            -OtherMenuItems @(
                New-CLIDialogButton -Text '&Back' -Back
                New-CLIDialogButton -Text '&Exit' -Exit
            ) -EmptyArrayMessage 'No certificate is available for renewal.' `
            -FooterMessage '' -SeparatorColor Blue -HeaderTextInSeparator -Space -DontShowPageNumberWhenOnlyOnePage
        if (Test-DialogAction $oAction -Action 'Exit') { return $oAction }
        if (Test-DialogAction $oAction) { return }
        $oActionResult = $null
        switch ($oAction.Value.Id) {
            'Renew' {
                $oActionResult = New-PKISignedCertAndPFX_CLI -OpenSSLPath $OpenSSLPath -ItemsMode `
                    -InitialValues (ConvertTo-CertFormValues -Certificate $oCertificate)
            }
            'CSR' {
                $oActionResult = New-CSR_CLI -OpenSSLPath $OpenSSLPath -ItemsMode `
                    -InitialValues (ConvertTo-CertFormValues -Certificate $oCertificate)
            }
            'Windows' { Show-CertificateInWindowsViewer -Certificate $oCertificate }
            'OpenSSL' { Show-CertificateOpenSSLText -Certificate $oCertificate -OpenSSLPath $OpenSSLPath }
        }
        if (Test-DialogAction $oActionResult -Action 'Exit') { return $oActionResult }
    }
}
