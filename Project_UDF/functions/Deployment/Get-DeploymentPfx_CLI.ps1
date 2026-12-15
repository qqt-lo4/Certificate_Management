function Get-DeploymentPfx_CLI {
    # Shared by the "Change the certificate of an application server" menus (RDS, SQL Server):
    # asks where the certificate comes from (renewal, new PKI request or existing PFX), produces
    # or selects the PFX, opens it with its password and checks it holds a private key.
    # Returns @{ PfxPath; Password; Certificate }, or nothing when the user goes back or on failure.
    Param(
        [Parameter(Mandatory)]
        [string]$ServerName,
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$CurrentCertificate,
        [string]$OpenSSLPath,
        [switch]$ExportablePrivateKey
    )
    $sPfxPath = $null
    $ssPfxPwd = $null
    $sPrivateKeyPath = $null
    $ssPrivateKeyPassword = $null
    while (-not $sPfxPath) {
        $sChoice = Read-CertificateSourceChoice -CurrentCertificate $CurrentCertificate
        if (-not $sChoice) { return }
        # (if/elseif rather than switch: "continue" inside a switch would not loop the while)
        if ($sChoice -eq "Existing") {
            $sPrivateKeyPath = $null
            $ssPrivateKeyPassword = $null
            $oSel = Select-CLIFileFromFolder -Path (Get-ScriptDir -WorkingDir) -Filter "*.pfx" -Recurse -ColumnName "Folder" -AllowOtherFile -AllowBack `
                -SelectHeaderMessage "Select the PFX to deploy on $ServerName (or choose another file)" `
                -OtherFilePromptText "Enter the path to the PFX file to deploy" `
                -EmptyArrayMessage "No PFX found in the working folders - use 'Select Another File'" `
                -SeparatorColor Blue
            if (-not $oSel -or ($oSel.PSTypeNames -and $oSel.PSTypeNames[0] -eq "DialogResult.Action.Back")) { continue }
            if ($oSel.Value) { $sPfxPath = $oSel.Value.FullName }
            continue
        } elseif ($sChoice -eq "Renew") {
            $hPrebuilt = New-RenewalCSR -FormValues (ConvertTo-CertFormValues -Certificate $CurrentCertificate)
            if ($null -eq $hPrebuilt) { return }
            if ($hPrebuilt.PSTypeNames -and $hPrebuilt.PSTypeNames[0] -like "DialogResult.Action.*") { continue }
            $oPfx = New-PKISignedCertAndPFX_CLI -OpenSSLPath $OpenSSLPath -ItemsMode -PrebuiltCSR $hPrebuilt -ForWindowsStore
        } else {
            # "NewBlank" ignores the current certificate (e.g. self-signed with wrong information)
            $hInit = if ($CurrentCertificate -and $sChoice -ne "NewBlank") {
                ConvertTo-CertFormValues -Certificate $CurrentCertificate
            } else {
                @{ CertAndSAN = @{
                    CertificateObject = [ordered]@{ CommonName = $ServerName; Organisation = ""; OrganisationalUnit = ""; Locality = ""; State = ""; CountryCode = "" }
                    SAN = @{ SANdns = @($ServerName) }
                } }
            }
            $oPfx = New-PKISignedCertAndPFX_CLI -OpenSSLPath $OpenSSLPath -ItemsMode -InitialValues $hInit -ForWindowsStore
        }
        # Renew / New: Back in the wizard returns to the choice, a failure stops here
        if ($oPfx -and $oPfx.PSTypeNames -and $oPfx.PSTypeNames[0] -like "DialogResult.Action.*") { continue }
        if (-not ($oPfx -and $oPfx.PfxPath)) {
            Write-Host "The certificate was not generated, nothing has been deployed." -ForegroundColor Red
            Write-Host ""
            return
        }
        $sPfxPath = $oPfx.PfxPath
        $ssPfxPwd = $oPfx.Password
        $sPrivateKeyPath = $oPfx.PrivateKeyPath
        $ssPrivateKeyPassword = $oPfx.PrivateKeyPassword
    }

    # PFX password, validated by actually opening the PFX (skipped when we just generated it)
    $oNewCert = $null
    $eKeyStorageFlags = if ($ExportablePrivateKey -and -not $sPrivateKeyPath) {
        [System.Security.Cryptography.X509Certificates.X509KeyStorageFlags]::Exportable
    } else {
        [System.Security.Cryptography.X509Certificates.X509KeyStorageFlags]::DefaultKeySet
    }
    if ($ssPfxPwd) {
        $pBSTR = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($ssPfxPwd)
        try {
            $oNewCert = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2(
                $sPfxPath, [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($pBSTR), $eKeyStorageFlags)
        } catch {
            $oNewCert = $null
        } finally {
            [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pBSTR)
        }
    }
    while (-not $oNewCert) {
        $ssPfxPwd = Read-Host -AsSecureString -Prompt "PFX password (leave empty if none)"
        $pBSTR = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($ssPfxPwd)
        try {
            $sPlain = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($pBSTR)
            $oNewCert = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($sPfxPath, $sPlain, $eKeyStorageFlags)
            break
        } catch {
            Write-Host "Cannot open the PFX with this password. Please try again." -ForegroundColor Red
        } finally {
            [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pBSTR)
        }
    }
    if (-not $oNewCert.HasPrivateKey) {
        Write-Host "This PFX does not contain a private key: it cannot be deployed on a server." -ForegroundColor Red
        Write-Host ""
        return
    }
    return [pscustomobject]@{
        PfxPath     = $sPfxPath
        Password    = $ssPfxPwd
        PrivateKeyPath = $sPrivateKeyPath
        PrivateKeyPassword = $ssPrivateKeyPassword
        Certificate = $oNewCert
    }
}
