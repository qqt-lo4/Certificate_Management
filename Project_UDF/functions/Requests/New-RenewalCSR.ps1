function New-RenewalCSR {
    # Builds a CSR (same shape as Read-CSR output) that reuses the subject and SAN of a certificate.
    # CA and template come from the most recent working folder generated for the same CN; when none
    # is found they are asked. Only the private key password is always asked.
    # Returns @{ CSR; MoreInfo }, a DialogResult.Action.Back, or $null on error.
    Param(
        [Parameter(Mandatory)]
        [hashtable]$FormValues
    )
    $hCertObj = $FormValues.CertAndSAN.CertificateObject
    $hSAN = $FormValues.CertAndSAN.SAN
    $sCN = $hCertObj.CommonName
    if (-not $sCN) {
        Write-Host "The current certificate has no Common Name: use 'Generate a new certificate' instead." -ForegroundColor Yellow
        return New-DialogResultAction -Action "Back"
    }

    # 1. CA and template: reuse the previous request made for this CN, if any
    $sCAName = $null; $sTemplate = $null; $sPKIServer = $null; $sPrevFolder = $null
    $sCNRegex = "(^|,\s*)CN=" + [regex]::Escape($sCN) + "(,|$)"
    foreach ($oDir in (Get-ChildItem -Path (Get-ScriptDir -WorkingDir) -Directory | Sort-Object LastWriteTime -Descending)) {
        $oInfo = Get-CertInfo -CertFolder $oDir.FullName
        if (-not ($oInfo -and $oInfo.CSR -and $oInfo.MoreInfo -and $oInfo.MoreInfo.CAName)) { continue }
        if (($oInfo.CSR.CommonName -eq $sCN) -or ($oInfo.CSR.Subject -match $sCNRegex)) {
            $sCAName = $oInfo.MoreInfo.CAName
            $sTemplate = $oInfo.CSR.CertificateTemplate
            $sPKIServer = $oInfo.MoreInfo.PKIServer
            $sPrevFolder = $oDir.Name
            break
        }
    }
    if (-not $sCAName) {
        Write-Host "No previous request found for $sCN in the working folders: please choose the CA and the template." -ForegroundColor Yellow
        $oCA = if ($ScriptConfig.CAFilter) { Read-CA $ScriptConfig.CAFilter } else { Read-CA }
        if ($null -ne $oCA -and $oCA.PSObject.TypeNames[0] -eq "DialogResult.Action.Back") { return $oCA }
        if (-not (($null -ne $oCA) -and ($oCA.PSObject.TypeNames[0] -eq "ADcertificationAuthority"))) {
            Write-Host "No certificate authority selected." -ForegroundColor Yellow
            return New-DialogResultAction -Action "Back"
        }
        $sCAName = $oCA.Name
        $oTemplate = if ($ScriptConfig.TemplateFilter) {
            Read-TemplateName -CA $sCAName -TemplateFilter $ScriptConfig.TemplateFilter
        } else {
            Read-TemplateName -CA $sCAName
        }
        if ($null -ne $oTemplate -and $oTemplate.PSObject.TypeNames[0] -eq "DialogResult.Action.Back") { return $oTemplate }
        if (($oTemplate -is [hashtable]) -and $oTemplate.CertificateTemplate) { $sTemplate = $oTemplate.CertificateTemplate }
    }
    if (-not $sPKIServer) {
        $sPKIServer = (Get-CAEnrollmentServices -NameFilter ("^" + $sCAName + "$")).DNSHostName
    }
    if (-not $sPKIServer) {
        Write-Host "Could not resolve the PKI server for CA '$sCAName'." -ForegroundColor Red
        return $null
    }

    # 2. Summary and confirmation
    Write-Host ""
    Write-Host "------------------------ Certificate renewal ------------------------" -ForegroundColor Blue
    foreach ($k in $hCertObj.Keys) {
        if ($hCertObj[$k]) { Write-Host ("{0,-20}: {1}" -f $k, $hCertObj[$k]) }
    }
    Write-Host ("{0,-20}: {1}" -f "SAN (DNS)", (@($hSAN.SANdns) -join ", "))
    if ($hSAN.SANipaddress) { Write-Host ("{0,-20}: {1}" -f "SAN (IP)", (@($hSAN.SANipaddress) -join ", ")) }
    Write-Host ("{0,-20}: {1}" -f "CA", $sCAName)
    Write-Host ("{0,-20}: {1}" -f "Template", $(if ($sTemplate) { $sTemplate } else { "(none)" }))
    if ($sPrevFolder) { Write-Host ("{0,-20}: {1}" -f "CA/template from", $sPrevFolder) -ForegroundColor DarkGray }
    Write-Host "---------------------------------------------------------------------" -ForegroundColor Blue
    $sConfirm = Invoke-YesNoCLIDialog -YN -Vertical -Message "Generate the new certificate with these parameters?" `
        -YesButtonText "&Yes, generate it" -NoButtonText "&No, go back"
    if ($sConfirm -ne "Yes") { return New-DialogResultAction -Action "Back" }

    # 3. Private key password, then the working folder (named after the CN, no dialog)
    $hKey = Read-KeyPassword -AllowBack
    if ($hKey.PSTypeNames -and $hKey.PSTypeNames[0] -like "DialogResult.Action.*") { return $hKey }
    $hFiles = Read-FileNames -FriendlyName $sCN

    $hCSR = @{}
    foreach ($k in $hCertObj.Keys) { $hCSR[$k] = $hCertObj[$k] }
    foreach ($k in $hSAN.Keys) { $hCSR[$k] = $hSAN[$k] }
    if ($sTemplate) { $hCSR.CertificateTemplate = $sTemplate }
    foreach ($k in $hKey.Keys) { $hCSR[$k] = $hKey[$k] }
    foreach ($k in $hFiles.Keys) { $hCSR[$k] = $hFiles[$k] }
    return @{
        CSR      = $hCSR
        MoreInfo = @{ PKIServer = $sPKIServer; CAName = $sCAName }
    }
}
