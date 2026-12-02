function New-NameshieldCertificateOrder_CLI {
    # Orders a certificate from Nameshield: the key and CSR are generated in a working folder (as for
    # the PKI), the order is saved in CertInfo.json, then the certificate can be retrieved and a PFX built.
    $oSession = Get-NameshieldSession_CLI
    if (-not $oSession) { return }
    $sEnvironment = $oSession.Environment

    try {
        $aProducts = @(Get-NameshieldCertificateResource -Session $oSession -Resource products | Where-Object { $_.attributes.can_be_ordered })
        $aContacts = @(Get-NameshieldCertificateResource -Session $oSession -Resource contacts)
        $aOrganizations = @(Get-NameshieldCertificateResource -Session $oSession -Resource organizations)
    } catch {
        Write-Host "Could not read the Nameshield catalog: $_" -ForegroundColor Red
        return
    }

    # 1. Product and duration
    $oProductSelection = Select-CLIDialogObjectInArray -Objects $aProducts `
        -SelectedColumns @(
            @{ l = 'Id'; e = { $_.id } }
            @{ l = 'Product'; e = { $_.attributes.name }; AutoWidth = $true }
            @{ l = 'Authority'; e = { $_.attributes.authority_name } }
            @{ l = 'Durations'; e = { @($_.attributes.allowed_durations) -join ', ' } }
            @{ l = 'Max SAN'; e = { $_.attributes.max_sans } }
            @{ l = 'Wildcard'; e = { if ($_.attributes.allow_wildcard) { 'Yes' } else { 'No' } } }
        ) -SelectHeaderMessage "Nameshield $sEnvironment - product to order" `
        -OtherMenuItems @(
            New-CLIDialogButton -Text '&Back' -Back
            New-CLIDialogButton -Text '&Exit' -Exit
        ) -EmptyArrayMessage 'No orderable product' -ItemsPerPage 15 -Space:$false -HeaderTextInSeparator
    if (Test-DialogAction $oProductSelection -Action 'Exit') { return $oProductSelection }
    if (Test-DialogAction $oProductSelection) { return }
    $oProduct = $oProductSelection.Value
    $oProductAttributes = $oProduct.attributes

    $aDurations = @($oProductAttributes.allowed_durations | Where-Object { $_ })
    $sDuration = if ($aDurations.Count -le 1) {
        $aDurations | Select-Object -First 1
    } else {
        $oDurationSelection = Select-CLIDialogObjectInArray -Objects @($aDurations | ForEach-Object { [PSCustomObject]@{ Duration = $_ } }) `
            -SelectedColumns @{ l = 'Duration'; e = { $_.Duration } } -SelectHeaderMessage 'Certificate duration' `
            -OtherMenuItems @(New-CLIDialogButton -Text '&Back' -Back) `
            -FooterMessage '' -SeparatorColor Blue -HeaderTextInSeparator -Space -DontShowPageNumberWhenOnlyOnePage
        if (Test-DialogAction $oDurationSelection) { return }
        $oDurationSelection.Value.Duration
    }

    # 2. Contacts and organization (Nameshield may require them depending on the product)
    $sAdminContactId = Select-NameshieldResourceId_CLI -Resources $aContacts -Header 'Administrative contact'
    if ($sAdminContactId -isnot [string]) { if (Test-DialogAction $sAdminContactId -Action 'Exit') { return $sAdminContactId }; return }
    $sTechContactId = Select-NameshieldResourceId_CLI -Resources $aContacts -Header 'Technical contact'
    if ($sTechContactId -isnot [string]) { if (Test-DialogAction $sTechContactId -Action 'Exit') { return $sTechContactId }; return }
    $sOrganizationId = Select-NameshieldResourceId_CLI -Resources $aOrganizations -Header 'Organization (OV / EV products)'
    if ($sOrganizationId -isnot [string]) { if (Test-DialogAction $sOrganizationId -Action 'Exit') { return $sOrganizationId }; return }

    # 3. Subject and SAN, checked against the product rules
    $oCertAndSAN = Read-CertObjectAndSAN -AllowBack
    if (Test-DialogAction $oCertAndSAN) { return }
    $hCertObject = $oCertAndSAN.CertificateObject
    $hSAN = $oCertAndSAN.SAN
    $sCN = $hCertObject.CommonName
    $aExtraSAN = @($hSAN.SANdns | Where-Object { $_ -and $_ -ne $sCN })
    $aProblems = @()
    if (-not $sCN) { $aProblems += 'A Common Name is required.' }
    if ($hSAN.SANipaddress) { $aProblems += 'Public certificate authorities do not issue certificates for IP addresses.' }
    if (-not $oProductAttributes.allow_wildcard -and (@($sCN) + $aExtraSAN) -match '\*') { $aProblems += 'This product does not allow wildcards.' }
    if ($null -ne $oProductAttributes.max_sans -and $aExtraSAN.Count -gt [int]$oProductAttributes.max_sans) {
        $aProblems += "This product allows $($oProductAttributes.max_sans) additional SAN(s), $($aExtraSAN.Count) entered: $($aExtraSAN -join ', ')."
    }
    if ($null -ne $oProductAttributes.min_sans -and $aExtraSAN.Count -lt [int]$oProductAttributes.min_sans) {
        $aProblems += "This product requires at least $($oProductAttributes.min_sans) additional SAN(s)."
    }
    if ($aProblems.Count -gt 0) {
        foreach ($sProblem in $aProblems) { Write-Host $sProblem -ForegroundColor Red }
        Write-Host ''
        return
    }

    # 4. Private key password
    $hKey = Read-KeyPassword -AllowBack
    if (Test-DialogAction $hKey) { return }

    # 5. Summary and confirmation
    Write-Host ''
    Write-Host "--------------------- Nameshield order ($sEnvironment) ---------------------" -ForegroundColor Blue
    [pscustomobject][ordered]@{
        Product = "{0} (id {1})" -f $oProductAttributes.name, $oProduct.id
        Duration = $sDuration
        'Common name' = $sCN
        'Additional SAN' = $(if ($aExtraSAN.Count) { $aExtraSAN } else { '(none)' })
        'Admin contact' = $(if ($sAdminContactId) { $sAdminContactId } else { '(none)' })
        'Tech contact' = $(if ($sTechContactId) { $sTechContactId } else { '(none)' })
        Organization = $(if ($sOrganizationId) { $sOrganizationId } else { '(none)' })
        'Validation methods' = @($oProductAttributes.allowed_validation_methods) -join ', '
    } | Format-ListCustom -IgnoreEmptyProperties -PropertiesColor Green
    Write-Host '---------------------------------------------------------------------' -ForegroundColor Blue
    $sMessage = if ($sEnvironment -eq 'Production') {
        'This PRODUCTION order may be invoiced. Generate the key and send the order?'
    } else {
        'Generate the key and send this order to Nameshield OTE?'
    }
    $sConfirm = Invoke-YesNoCLIDialog -YN -Vertical -Recommended No -Message $sMessage `
        -YesButtonText '&Yes, order it' -NoButtonText '&No, cancel'
    if ($sConfirm -ne 'Yes') { return }

    # 6. Key and CSR in a new working folder named after the CN
    $hFiles = Read-FileNames -FriendlyName $sCN
    $hCSR = @{}
    foreach ($sKey in $hCertObject.Keys) { $hCSR[$sKey] = $hCertObject[$sKey] }
    foreach ($sKey in $hSAN.Keys) { $hCSR[$sKey] = $hSAN[$sKey] }
    foreach ($sKey in $hKey.Keys) { $hCSR[$sKey] = $hKey[$sKey] }
    foreach ($sKey in $hFiles.Keys) { $hCSR[$sKey] = $hFiles[$sKey] }
    $oCSR = New-CSR_CLI -OpenSSLPath $OpenSSLPath -PrebuiltCSR @{ CSR = $hCSR; MoreInfo = @{ PKIServer = ''; CAName = ''; Provider = 'Nameshield' } }
    if (-not ($oCSR -and $oCSR.CSR.CSROutPath -and (Test-Path -LiteralPath $oCSR.CSR.CSROutPath))) {
        Write-Host 'The CSR could not be generated, nothing has been ordered.' -ForegroundColor Red
        return
    }

    # 7. Order
    $hOrder = @{
        Session    = $oSession
        Csr        = Get-Content -LiteralPath $oCSR.CSR.CSROutPath -Raw
        ProductId  = [string]$oProduct.id
        CommonName = $sCN
        Force      = $true
    }
    if ($sDuration) { $hOrder.Duration = $sDuration }
    if ($aExtraSAN.Count -gt 0) { $hOrder.SubjectAlternativeName = $aExtraSAN }
    if ($sAdminContactId) { $hOrder.AdminContactId = $sAdminContactId }
    if ($sTechContactId) { $hOrder.TechContactId = $sTechContactId }
    if ($sOrganizationId) { $hOrder.OrganizationId = $sOrganizationId }
    try {
        $oOrder = New-NameshieldCertificateOrder @hOrder -ErrorAction Stop
    } catch {
        Write-Host "The Nameshield order failed: $_" -ForegroundColor Red
        Write-Host "The key and CSR are kept in $($oCSR.Folder)." -ForegroundColor Yellow
        Write-Host ''
        return
    }
    $oCertInfo = Get-CertInfo -CertFolder $oCSR.Folder
    $oCertInfo | Add-Member -NotePropertyName 'NameshieldOrder' -Force -NotePropertyValue ([PSCustomObject]@{
        Id          = [string]$oOrder.id
        Environment = $sEnvironment
        ProductId   = [string]$oProduct.id
        Product     = $oProductAttributes.name
        Duration    = $sDuration
        Status      = $oOrder.attributes.status
        OrderedOn   = (Get-Date).ToString('s')
    })
    Save-CertInfo -CertFolder $oCSR.Folder -CertInfo $oCertInfo
    Write-Host "Order $($oOrder.id) sent (status: $($oOrder.attributes.status))." -ForegroundColor Green
    Write-Host ''

    $sWait = Invoke-YesNoCLIDialog -YN -Vertical -Message 'Wait for the certificate now?' `
        -YesButtonText '&Yes, wait and build the PFX' -NoButtonText '&Later (use "Retrieve an ordered certificate")'
    if ($sWait -eq 'Yes') {
        return Receive-NameshieldCertificate_CLI -CertFolder $oCSR.Folder -KeyPassword $oCSR.CSR.KeyPassword
    }
}
