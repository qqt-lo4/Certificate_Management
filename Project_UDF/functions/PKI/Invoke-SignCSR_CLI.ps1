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

    # 4. CA, template, submission, issuance and retrieval into a working folder named after the CN
    $null = Invoke-PKISignCSRFile_CLI -CSRPath $sCSRPath -CSRInfo $oCSRInfo
}
