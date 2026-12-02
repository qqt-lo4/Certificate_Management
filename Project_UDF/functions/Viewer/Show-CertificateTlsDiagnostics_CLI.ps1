function Show-CertificateTlsDiagnostics_CLI {
    Param(
        [Parameter(Mandatory)]
        [pscustomobject]$ConnectionInfo,

        [Parameter(Mandatory)]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$Certificate,

        [object[]]$NavigationButtons
    )

    $eTls13 = if ([Enum]::GetNames([System.Security.Authentication.SslProtocols]) -contains "Tls13") {
        [Enum]::Parse([System.Security.Authentication.SslProtocols], "Tls13")
    } else {
        $null
    }
    $aTlsVersions = @(
        [pscustomobject]@{ Name = "TLS 1.0"; Protocol = [System.Security.Authentication.SslProtocols]::Tls }
        [pscustomobject]@{ Name = "TLS 1.1"; Protocol = [System.Security.Authentication.SslProtocols]::Tls11 }
        [pscustomobject]@{ Name = "TLS 1.2"; Protocol = [System.Security.Authentication.SslProtocols]::Tls12 }
        [pscustomobject]@{ Name = "TLS 1.3"; Protocol = $eTls13 }
    )
    $aResults = foreach ($oTlsVersion in $aTlsVersions) {
        $sStatus = "No handshake"
        $sCipher = ""
        $sKeyExchange = ""
        $sHash = ""
        $sCertificateSignature = ""
        $sCertificateThumbprint = ""
        $sSameCertificate = ""
        $sDetails = ""

        if ($null -eq $oTlsVersion.Protocol) {
            $sStatus = "Unavailable on this client"
            $sDetails = "This .NET runtime does not expose TLS 1.3."
        } else {
            $oTlsDetails = $null
            $oTestCertificate = $null
            $hTlsParameters = @{
                TimeoutSeconds = 5
                SslProtocol = $oTlsVersion.Protocol
                TlsDetails = [ref]$oTlsDetails
            }
            try {
                switch ($ConnectionInfo.Transport) {
                    "TLS direct" {
                        $sUriHost = $ConnectionInfo.HostName
                        if ($sUriHost.Contains(":") -and -not $sUriHost.StartsWith("[")) { $sUriHost = "[$sUriHost]" }
                        $sUrl = "https://${sUriHost}:$($ConnectionInfo.Port)"
                        $oTestCertificate = Get-CertificateFromUrl -Url $sUrl @hTlsParameters
                    }
                    "RDP" {
                        $oTestCertificate = Get-CertificateFromRDP -ComputerName $ConnectionInfo.HostName -Port $ConnectionInfo.Port @hTlsParameters
                    }
                    "SQL Server" {
                        $hSqlParameters = $hTlsParameters + @{ ComputerName = $ConnectionInfo.HostName }
                        if ($ConnectionInfo.InstanceName) { $hSqlParameters.InstanceName = $ConnectionInfo.InstanceName }
                        if ($ConnectionInfo.Port) { $hSqlParameters.Port = [int]$ConnectionInfo.Port }
                        $oTestCertificate = Get-CertificateFromSqlServer @hSqlParameters
                    }
                    default { throw "Unsupported TLS transport '$($ConnectionInfo.Transport)'." }
                }
                $sStatus = "Negotiated"
                $sCipher = $oTlsDetails.CipherSuite
                if (-not $sCipher -and $oTlsDetails.CipherAlgorithm -ne "None") {
                    $sCipher = "$($oTlsDetails.CipherAlgorithm) ($($oTlsDetails.CipherStrength) bits)"
                }
                if (-not $sCipher) { $sCipher = "Not exposed by this runtime" }
                $sKeyExchange = if ($oTlsDetails.KeyExchangeAlgorithm -eq "None") {
                    "Not exposed by this runtime"
                } elseif ($oTlsDetails.KeyExchangeAlgorithm -eq "44550") {
                    "ECDH ($($oTlsDetails.KeyExchangeStrength) bits)"
                } else {
                    "$($oTlsDetails.KeyExchangeAlgorithm) ($($oTlsDetails.KeyExchangeStrength) bits)"
                }
                $sHash = if ($oTlsDetails.HashAlgorithm -eq "None") {
                    "Not exposed by this runtime"
                } else {
                    $oTlsDetails.HashAlgorithm
                }
                $sCertificateSignature = $oTestCertificate.SignatureAlgorithm.FriendlyName
                $sCertificateThumbprint = $oTestCertificate.Thumbprint
                $sSameCertificate = if ($sCertificateThumbprint -eq $Certificate.Thumbprint) { "Yes" } else { "No" }
            } catch {
                $oInner = $_.Exception
                while ($oInner.InnerException) { $oInner = $oInner.InnerException }
                $sDetails = $oInner.Message
            } finally {
                if ($oTestCertificate) { $oTestCertificate.Dispose() }
            }
        }

        [pscustomobject]@{
            Version = $oTlsVersion.Name
            Status = $sStatus
            Cipher = $sCipher
            KeyExchange = $sKeyExchange
            Hash = $sHash
            CertificateSignature = $sCertificateSignature
            CertificateThumbprint = $sCertificateThumbprint
            SameCertificate = $sSameCertificate
            Details = $sDetails
        }
    }

    while ($true) {
        $oSelection = Select-CLIDialogObjectInArray -Objects @($aResults) `
            -SelectedColumns @(
                @{ l = "TLS version"; e = { $_.Version } }
                @{ l = "Status"; e = { $_.Status } }
                @{ l = "Cipher suite / algorithm"; e = { $_.Cipher }; AutoWidth = $true }
                @{ l = "Key exchange"; e = { $_.KeyExchange } }
                @{ l = "Hash"; e = { $_.Hash } }
                @{ l = "Certificate signature"; e = { $_.CertificateSignature } }
                @{ l = "Certificate thumbprint"; e = { $_.CertificateThumbprint } }
                @{ l = "Same certificate"; e = { $_.SameCertificate } }
                @{ l = "Details"; e = { $_.Details } }
            ) `
            -SelectHeaderMessage "TLS diagnostics for $($ConnectionInfo.Transport) at $($ConnectionInfo.HostName):$($ConnectionInfo.Port)" `
            -OtherMenuItems $NavigationButtons `
            -SeparatorColor ([System.ConsoleColor]::Blue) -HeaderTextInSeparator -Space -DontShowPageNumberWhenOnlyOnePage #`
            #-FooterMessage "Each version uses a new connection. Failures may be caused by local Schannel policy. Certificate signature is not the TLS handshake signature; SSLv2 and SSLv3 are not tested."
        if (Test-DialogAction $oSelection -Action "Exit") { return $oSelection }
        if (Test-DialogAction $oSelection -Action "Back") { return }
        if (-not ($oSelection.PSTypeNames -and $oSelection.PSTypeNames[0] -eq "DialogResult.Value")) { return }

        $oTlsResult = $oSelection.Value
        $sFailureDetails = if ($oTlsResult.Details) { $oTlsResult.Details } else { "None" }
        $aTlsProperties = @(
            [pscustomobject]@{ Header = "Result"; Value = $oTlsResult.Status }
            [pscustomobject]@{ Header = "Cipher suite / algorithm"; Value = if ($oTlsResult.Cipher) { $oTlsResult.Cipher } else { "Not negotiated" } }
            [pscustomobject]@{ Header = "Key exchange"; Value = if ($oTlsResult.KeyExchange) { $oTlsResult.KeyExchange } else { "Not negotiated" } }
            [pscustomobject]@{ Header = "Hash algorithm"; Value = if ($oTlsResult.Hash) { $oTlsResult.Hash } else { "Not negotiated" } }
            [pscustomobject]@{ Header = "Certificate signature"; Value = if ($oTlsResult.CertificateSignature) { $oTlsResult.CertificateSignature } else { "Not available" } }
            [pscustomobject]@{ Header = "Certificate thumbprint"; Value = if ($oTlsResult.CertificateThumbprint) { $oTlsResult.CertificateThumbprint } else { "Not available" } }
            [pscustomobject]@{ Header = "Same certificate"; Value = if ($oTlsResult.SameCertificate) { $oTlsResult.SameCertificate } else { "Not available" } }
            [pscustomobject]@{ Header = "Details"; Value = $sFailureDetails }
        )
        $iPropertyHeaderWidth = ($aTlsProperties | ForEach-Object { $_.Header.Length } | Measure-Object -Maximum).Maximum
        $aDetailRows = @(
            New-CLIDialogSeparator -AutoLength -ForegroundColor ([System.ConsoleColor]::Blue) -Text "$($oTlsResult.Version) handshake details"
            foreach ($oTlsProperty in $aTlsProperties) {
                New-CLIDialogProperty -Header $oTlsProperty.Header -Text $oTlsProperty.Value -SeparatorLocation $iPropertyHeaderWidth
            }
            New-CLIDialogSeparator -AutoLength -ForegroundColor ([System.ConsoleColor]::Blue)
            New-CLIDialogObjectsRow -Row $NavigationButtons
        )
        $oDetailsDialog = New-CLIDialog -Rows $aDetailRows
        $oDetailsResult = Invoke-CLIDialog -InputObject $oDetailsDialog
        if (Test-DialogAction $oDetailsResult -Action "Exit") { return $oDetailsResult }
    }
}
