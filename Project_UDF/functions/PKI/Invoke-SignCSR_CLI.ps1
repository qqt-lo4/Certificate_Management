function Invoke-SignCSR_CLI {
    # Sign a CSR provided as input: the CSR file path is entered directly (it usually comes
    # from someone else), the CSR is displayed first (the signer may refuse), the signer
    # chooses the CA and the template (the requester rarely provides one), and the signed
    # certificate + chain are written to a new working folder named after the subject CN.
    # No PFX is produced: the private key belongs to the requester, not to the signer.

    # 1. Enter the CSR file path
    $oPath = Read-CLIDialogFilePath -Header "Enter the path to the CSR file to sign" `
        -PropertyName "CSR path" -AllowBack -ErrorMessage "File not found"
    if ($null -eq $oPath) { return }
    if ($oPath.PSTypeNames -and $oPath.PSTypeNames[0] -like "DialogResult.Action.*") { return }
    $sCSRPath = if ($oPath -is [System.IO.FileInfo]) { $oPath.FullName } else { ([string]$oPath).Trim().Trim('"').Trim("'") }

    # 2. Parse and display the CSR before signing
    $oCSRInfo = try {
        Get-CSRInfo -Path $sCSRPath
    } catch {
        Write-Host "Unable to read the CSR: $_" -ForegroundColor Red
        Write-Host ""
        return
    }
    Write-Host ""
    Write-Host "-------------------------- CSR to sign --------------------------" -ForegroundColor Blue
    Write-CSRInfoToHost -CSRInfo $oCSRInfo
    Write-Host ("Public key`t: {0} {1} bits" -f $oCSRInfo.PublicKeyAlgorithm, $oCSRInfo.PublicKeySize)
    Write-Host ("Hash`t`t: {0}" -f $oCSRInfo.HashAlgorithm)
    Write-Host "-----------------------------------------------------------------" -ForegroundColor Blue
    Write-Host ""

    # 3. Confirm intent (the signer may decline)
    $sConfirm = Invoke-YesNoCLIDialog -YN -Vertical -Message "Do you want to sign this CSR?" `
        -YesButtonText "&Yes, sign it" -NoButtonText "&No, do not sign"
    if ($sConfirm -ne "Yes") { return }

    # 4. Choose the CA
    $oCA = if ($ScriptConfig.CAFilter -and ($ScriptConfig.CAFilter -ne "")) { Read-CA $ScriptConfig.CAFilter } else { Read-CA }
    if ($null -ne $oCA -and $oCA.PSObject.TypeNames[0] -eq "DialogResult.Action.Back") { return }
    if (-not (($null -ne $oCA) -and ($oCA.PSObject.TypeNames[0] -eq "ADcertificationAuthority"))) {
        Write-Host "No certificate authority selected. Aborting." -ForegroundColor Yellow
        Write-Host ""
        return
    }
    $sCAName = $oCA.Name

    # 5. Choose the template (default to the one in the CSR, if any)
    $oTemplate = if ($ScriptConfig.TemplateFilter -and ($ScriptConfig.TemplateFilter -ne "")) {
        Read-TemplateName -CA $sCAName -TemplateFilter $ScriptConfig.TemplateFilter -DefaultTemplateName $oCSRInfo.TemplateName
    } else {
        Read-TemplateName -CA $sCAName -DefaultTemplateName $oCSRInfo.TemplateName
    }
    if ($null -ne $oTemplate -and $oTemplate.PSObject.TypeNames[0] -eq "DialogResult.Action.Back") { return }
    $sTemplateName = if (($oTemplate -is [hashtable]) -and $oTemplate.CertificateTemplate) { $oTemplate.CertificateTemplate } else { "" }

    # 6. Resolve the PKI server hosting the CA and connect
    $sPKIServer = (Get-CAEnrollmentServices -NameFilter ("^" + $sCAName + "$")).DNSHostName
    if (-not $sPKIServer) {
        Write-Host "Could not resolve the PKI server for CA '$sCAName'." -ForegroundColor Red
        Write-Host ""
        return
    }
    if (-not (Connect-PKIServer -PKIServer $sPKIServer)) {
        Write-Error "Can't connect to PKI server"
        return
    }

    # 7. Submit the CSR (with the chosen template)
    $hSubmit = @{
        CSRContent = (Get-Content -Path $sCSRPath -Raw)
        CAName     = $sCAName
        Session    = $Global:PKISession
    }
    if ($sTemplateName) { $hSubmit.TemplateName = $sTemplateName }
    Write-Host "------------------------- Send-CSRToCA --------------------------" -ForegroundColor Blue
    $oSubmit = Send-CSRToCA @hSubmit
    if (-not $oSubmit.Success) {
        Write-Host "CSR submission failed (disposition $($oSubmit.Disposition))." -ForegroundColor Red
        Write-Host ""
        return
    }
    Write-Host "CSR submitted. RequestID: $($oSubmit.RequestID)"
    $iRequestID = $oSubmit.RequestID

    # 8. If pending approval, issue it now (signer acts as approver)
    if ($oSubmit.Disposition -eq 5) {
        Write-Host "Request is pending approval; issuing it now..." -ForegroundColor Yellow
        $oSign = Sign-CSR -Session $Global:PKISession -RequestID $iRequestID -CAName $sCAName
        if (-not $oSign.Success) {
            Write-Host "Failed to issue the pending request." -ForegroundColor Red
            Write-Host ($oSign.Output -join "`n")
            Write-Host ""
            return
        }
    }

    # 9. Retrieve the signed certificate + chain into a new working folder named after the CN
    $sCN = if ($oCSRInfo.Subject -match "CN=([^,]+)") { $matches[1] } else { "signed-csr" }
    $sSafeName = ConvertTo-SafeFileName -Name $sCN
    $sOutFolder = Join-Path (Get-ScriptDir -WorkingDir) $sSafeName
    if (Test-Path $sOutFolder) {
        $sOutFolder = $sOutFolder + "_" + (Get-Date -Format "yyyyMMdd-HHmmss")
    }
    New-Item -Path $sOutFolder -ItemType Directory -Force | Out-Null
    $sOutCer = Join-Path $sOutFolder ($sSafeName + ".cer")
    $sOutP7b = Join-Path $sOutFolder ($sSafeName + ".p7b")

    Write-Host "--------------------- Get-IssuedCertificate ---------------------" -ForegroundColor Blue
    $oRetrieve = Get-IssuedCertificate -Session $Global:PKISession -RequestID $iRequestID -CAName $sCAName -CertOut $sOutCer -CertChainOut $sOutP7b
    if ($oRetrieve.Success) {
        Write-Host "Certificate signed successfully:" -ForegroundColor Green
        Write-Host "  $($oRetrieve.Cert)"
        Write-Host "  $($oRetrieve.CertChain)"
    } else {
        Write-Host "Failed to retrieve the signed certificate." -ForegroundColor Red
    }
    Write-Host ""
}
