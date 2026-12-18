function Show-CertificateSource_CLI {
    # Loads a certificate source (file path, HTTPS URL or host[:port]), lets the user pick the
    # certificate when the source holds several, displays it and offers more views.
    # Returns a DialogResult.Action.Exit when the user chose Exit, nothing on Back.
    Param(
        [Parameter(Mandatory)]
        [string]$Source,
        [string]$OpenSSLPath
    )
    $cSep = [System.ConsoleColor]::Blue
    $aNavButtons = @(
        New-CLIDialogButton -Text "&Back" -Back
        New-CLIDialogButton -Text "&Exit" -Exit
    )

    $hPfxThumbprints = @{}
    $bPfxSource = $false
    $aAdditionalCertificates = @()
    $hConnectionInfo = $null
    $aCerts = try {
        $aSourceCertificates = @(Get-CertificateFromInput -InputString $Source -ConnectionInfo ([ref]$hConnectionInfo))
        $sSourcePath = $Source.Trim().Trim('"').Trim("'")
        if (Test-Path -LiteralPath $sSourcePath -PathType Leaf) {
            try {
                $bPfxSource = [System.Security.Cryptography.X509Certificates.X509Certificate2]::GetCertContentType($sSourcePath) -eq
                    [System.Security.Cryptography.X509Certificates.X509ContentType]::Pfx
            } catch {
                $bPfxSource = $false
            }
        }
        if ($bPfxSource) {
            foreach ($oSourceCertificate in $aSourceCertificates) {
                $hPfxThumbprints[$oSourceCertificate.Thumbprint] = $true
            }
        }
        @(Get-SortedCertificateChain -Certificates $aSourceCertificates)
    } catch {
        Write-Host "Failed to load the certificate: $_" -ForegroundColor Red
        Write-Host ""
        return
    }
    if ($aCerts.Count -eq 0) {
        Write-Host "No certificate found." -ForegroundColor Yellow
        Write-Host ""
        return
    }

    $aCerts = @($aCerts)
    if ($bPfxSource) {
        $oPfxChain = New-Object System.Security.Cryptography.X509Certificates.X509Chain
        try {
            $oPfxChain.ChainPolicy.RevocationMode = [System.Security.Cryptography.X509Certificates.X509RevocationMode]::NoCheck
            $oPfxChain.ChainPolicy.UrlRetrievalTimeout = New-TimeSpan -Seconds 5
            if ($oPfxChain.ChainPolicy.PSObject.Properties['DisableCertificateDownloads']) {
                $oPfxChain.ChainPolicy.DisableCertificateDownloads = $true
            }
            foreach ($oSourceCertificate in $aCerts) {
                $oPfxChain.ChainPolicy.ExtraStore.Add($oSourceCertificate) | Out-Null
            }
            $null = $oPfxChain.Build($aCerts[0])
            foreach ($oElement in $oPfxChain.ChainElements) {
                if ($aCerts.Thumbprint -notcontains $oElement.Certificate.Thumbprint) {
                    $oAdditionalCertificate = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2(,$oElement.Certificate.RawData)
                    $aAdditionalCertificates += $oAdditionalCertificate
                    $aCerts += $oAdditionalCertificate
                }
            }
            $aCerts = @(Get-SortedCertificateChain -Certificates $aCerts)
        } catch {
            Write-Verbose "Could not complete the PFX certificate chain: $_"
        } finally {
            $oPfxChain.Dispose()
        }
    }

    try {
    while ($true) {
        # Several certificates (P7B, PEM bundle, PFX with its chain): choose one
        $oCert = if ($aCerts.Count -eq 1 -and -not $bPfxSource) {
            $aCerts[0]
        } else {
            $aItems = for ($i = 0; $i -lt $aCerts.Count; $i++) {
                $sRole = if ($i -eq 0) { "Leaf" } elseif ($aCerts[$i].Subject -eq $aCerts[$i].Issuer) { "Root" } else { "CA" }
                [pscustomobject]@{
                    Index = $i
                    Role = $sRole
                    InPfx = if ($bPfxSource) { if ($hPfxThumbprints.ContainsKey($aCerts[$i].Thumbprint)) { 'Yes' } else { 'No' } } else { $null }
                    Subject = $aCerts[$i].Subject
                    Expires = $aCerts[$i].NotAfter.ToString("yyyy-MM-dd")
                }
            }
            $aCertificateColumns = @(@{ l = "Role"; e = { $_.Role } })
            if ($bPfxSource) { $aCertificateColumns += @{ l = "In PFX"; e = { $_.InPfx } } }
            $aCertificateColumns += @(
                @{ l = "Subject"; e = { $_.Subject }; AutoWidth = $true }
                @{ l = "Expires"; e = { $_.Expires } }
            )
            $oCertSel = Select-CLIDialogObjectInArray -Objects @($aItems) `
                -SelectedColumns $aCertificateColumns `
                -SelectHeaderMessage "$($aCerts.Count) certificates, which one do you want to view?" `
                -OtherMenuItems $aNavButtons `
                -FooterMessage "" -SeparatorColor $cSep -HeaderTextInSeparator -Space -DontShowPageNumberWhenOnlyOnePage
            if (Test-DialogAction $oCertSel -Action "Exit") { return $oCertSel }
            if (Test-DialogAction $oCertSel) { return }
            $aCerts[$oCertSel.Value.Index]
        }

        Write-CertificateToHost -Certificate $oCert -ExtraCertificates $aCerts
        $oPKIClassification = Get-CertificatePKIClassification -Certificate $oCert -ExtraCertificates $aCerts
        $cPKISourceColor = switch ($oPKIClassification.Classification) {
            'External' { [System.ConsoleColor]::Green }
            'ADCS' { [System.ConsoleColor]::Cyan }
            'Internal' { [System.ConsoleColor]::Cyan }
            default { [System.ConsoleColor]::Yellow }
        }
        [pscustomobject]@{ 'Certificate source' = $oPKIClassification.Label } |
            Format-ListCustom -IgnoreEmptyProperties -PropertiesColor Green -PropertiesValuesToColor @(
                @{ Property = 'Certificate source'; Color = $cPKISourceColor; Pattern = '(?s)^.*$' }
            )
        Invoke-Pause

        # DNS and IP SAN: the ones the certificate request form accepts
        $aRequestSAN = @(Get-CertificateSAN -Certificate $oCert -AsList | Where-Object { $_.Type -in "DNS_NAME", "IP_ADDRESS" } | ForEach-Object { $_.Value })
        $aActions = @(
            [pscustomobject]@{ Id = "NewCert"; Text = "Create a new certificate from this one (subject and SAN pre-filled)" }
            [pscustomobject]@{ Id = "NewCSR"; Text = "Create only a CSR from this one (subject and SAN pre-filled)" }
        )
        if ($hConnectionInfo) {
            $aActions += [pscustomobject]@{ Id = "TlsDiagnostics"; Text = "Diagnose TLS protocol support" }
        }
        if ($aRequestSAN.Count -gt 0) {
            $aActions += [pscustomobject]@{ Id = "CopySAN"; Text = "Copy the DNS / IP SAN to the clipboard (one per line)" }
        }
        $aActions += @(
            [pscustomobject]@{ Id = "Windows"; Text = "Open in the Windows certificate viewer" }
            [pscustomobject]@{ Id = "OpenSSL"; Text = "Show the full details (OpenSSL)" }
        )
        while ($true) {
            $oAction = Select-CLIDialogObjectInArray -Objects $aActions `
                -SelectedColumns @{ l = "Action"; e = { $_.Text } } `
                -SelectHeaderMessage "What do you want to do?" `
                -OtherMenuItems $aNavButtons `
                -FooterMessage "" -SeparatorColor $cSep -HeaderTextInSeparator -Space -DontShowPageNumberWhenOnlyOnePage
            if (Test-DialogAction $oAction -Action "Exit") { return $oAction }
            if (Test-DialogAction $oAction) { break }
            switch ($oAction.Value.Id) {
                "NewCert" {
                    # Back in the wizard returns here; the result is not needed
                    $null = New-PKISignedCertAndPFX_CLI -OpenSSLPath $OpenSSLPath -ItemsMode -InitialValues (ConvertTo-CertFormValues -Certificate $oCert)
                }
                "NewCSR" {
                    $null = New-CSR_CLI -OpenSSLPath $OpenSSLPath -ItemsMode -InitialValues (ConvertTo-CertFormValues -Certificate $oCert)
                }
                "TlsDiagnostics" {
                    $oTlsResult = Show-CertificateTlsDiagnostics_CLI -ConnectionInfo $hConnectionInfo -Certificate $oCert -NavigationButtons $aNavButtons
                    if (Test-DialogAction $oTlsResult -Action "Exit") { return $oTlsResult }
                }
                "CopySAN" {
                    Set-Clipboard -Value ($aRequestSAN -join [Environment]::NewLine)
                    Write-Host "$($aRequestSAN.Count) SAN copied to the clipboard." -ForegroundColor Green
                    Write-Host ""
                }
                "Windows" { Show-CertificateInWindowsViewer -Certificate $oCert }
                "OpenSSL" { Show-CertificateOpenSSLText -Certificate $oCert -OpenSSLPath $OpenSSLPath }
            }
        }
        # Back from the certificate: to the certificate list, or out when there is only one
        if ($aCerts.Count -eq 1 -and -not $bPfxSource) { return }
    }
    } finally {
        foreach ($oAdditionalCertificate in $aAdditionalCertificates) {
            $oAdditionalCertificate.Dispose()
        }
    }
}
