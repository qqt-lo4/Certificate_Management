Param(
    [string]$InputDir,
    [string]$WorkingDir
)

$iModulesCount = 20
$i = 0

#region Include
# Remove the Mark-of-the-Web from the bundled native tools before using them. When this folder
# is downloaded from another machine and extracted from a ZIP, Windows tags every file with a
# Zone.Identifier (MOTW); the bundled OpenSSL and 7-Zip executables and their DLLs then refuse
# to run / load. All bundled binaries live under tools, so we unblock its *.exe and *.dll.
Get-ChildItem -Path (Join-Path $PSScriptRoot "tools") -Recurse -Include '*.exe', '*.dll' -File -ErrorAction SilentlyContinue |
    Unblock-File -ErrorAction SilentlyContinue

Write-Progress -Activity "Loading script modules" -Status "PSSomeActiveDirectoryThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeActiveDirectoryThings -Force
Write-Progress -Activity "Loading script modules" -Status "PSSomeAPIThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeAPIThings -Force
Write-Progress -Activity "Loading script modules" -Status "PSSomeAuthThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeAuthThings -Force
Write-Progress -Activity "Loading script modules" -Status "PSSomeCertificatesThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeCertificatesThings -Force -WarningAction SilentlyContinue
Write-Progress -Activity "Loading script modules" -Status "PSSomeCLIThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeCLIThings -Force
Write-Progress -Activity "Loading script modules" -Status "PSSomeCoreThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeCoreThings -Force
Write-Progress -Activity "Loading script modules" -Status "PSSomeDataThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeDataThings -Force
Write-Progress -Activity "Loading script modules" -Status "PSSomeFileThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeFileThings -Force
Write-Progress -Activity "Loading script modules" -Status "PSSomeMSSqlThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeMSSqlThings -Force
Write-Progress -Activity "Loading script modules" -Status "PSSomeNameshieldThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeNameshieldThings -Force
Write-Progress -Activity "Loading script modules" -Status "PSSomeNetworkThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeNetworkThings -Force
Write-Progress -Activity "Loading script modules" -Status "PSSomeNetScalerThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeNetScalerThings -Force
Write-Progress -Activity "Loading script modules" -Status "PSSomeCryptoThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeCryptoThings -Force
Write-Progress -Activity "Loading script modules" -Status "PSSomeShellThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeShellThings -Force
Write-Progress -Activity "Loading script modules" -Status "PSSomeSshThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeSshThings -Force
Write-Progress -Activity "Loading script modules" -Status "PSSomePowerDevicesThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomePowerDevicesThings -Force
Write-Progress -Activity "Loading script modules" -Status "PSSomeRDSThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeRDSThings -Force
Write-Progress -Activity "Loading script modules" -Status "PSSomeTrellixThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeTrellixThings -Force -WarningAction SilentlyContinue
Write-Progress -Activity "Loading script modules" -Status "PSSomeVMwareThings" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\UDF\PSSomeVMwareThings -Force
Write-Progress -Activity "Loading script modules" -Status "Project_UDF" -PercentComplete (($($i++; $i) / $iModulesCount) * 100)
Import-Module $PSScriptRoot\Project_UDF -Force
Write-Progress -Activity "Loading script modules" -Status "Loading end" -PercentComplete 100 -Completed
#endregion Include

#region script info
#scriptVersion=3.5
#endregion script info

#region Release notes
<#1.0: First release

1.1: 
Added:
- now there is a way to repeat the certificate object form (so you can validate entered values are correct)
- a way to not specify the template name
Fixed:
- the State value should be okay now (it was impossible to fill this value)
- corrected the form to allow CN with stars, and french accented letters for other values

1.1.1:
Changed:
- Changed Get-Credential to Read-Credential because of a bug

2.0:
- Added CN verification in SAN
- Added an all in one option (all old menu items are moved in "Advanced" menu)
- PKI work folder is no more hardcoded

2.1:
- Changed DN form for better UI
- Using Invoke-YesNoCLIDialog instead of Read-YesNoAnswer for better UI
- Changed main menu for better UI

2.2:
- Changed UI to allow back almost everywhere

2.3: 
- First public version
- Added import certificate from to create a new one
- Improved pfx creation :
    files are requested if not present,
    and missing CA certs are imported from user and computer stores

2.4:
- Added "Import from existing certificate" under Advanced > New Certificate Request to generate a CSR only from an existing certificate

2.5 (2026-06-21):
- Added "Sign a provided CSR": enter the path of a CSR, display it for review
  (the signer may decline), choose the CA and the template (the requester rarely
  provides one), and write the signed certificate + chain to a working folder named
  after the subject CN. No PFX is produced (the private key stays with the requester).
- Added "Export / Convert certificate": converts a PFX to other output formats
  (PFX with/without password, PEM combined, PEM separate, DER) through a single
  options form. The source PFX can be picked from a working-folder certificate or
  from any external file path (which is copied into a new working subfolder named
  "<pfx>_<date>" that becomes the working folder for the rest of the flow). When the
  output would contain an unencrypted private key, a password is enforced and the
  result is stored in a password-protected ZIP (AES-256 for security, or ZipCrypto
  for Windows Explorer compatibility).

2.6 (2026-10-25):
- Added "Change the certificate of an RDS server": connects to the server, shows the
  certificates currently in use, then deploys a PFX (from a working folder or any path).
  The deployment mode is auto-detected: on a Connection Broker the roles to update are
  chosen (RD Gateway, RD Web Access, RD Publishing, RD Redirector); on a standalone
  Session Host the certificate is bound to the RDP-tcp listener.
  The certificate to deploy can be:
    - renewed with the same parameters: subject and SAN of the current certificate, CA and
      template reused from the last request made for that CN (asked when none is found),
      only the private key password is asked,
    - a new certificate generated with the PKI (form pre-filled from the current certificate),
    - an existing PFX (working folder or any path).
  A PFX generated this way is deployed directly (no password prompt again).

2.7 (2026-11-06):
- Added "View a certificate": choose a working folder then one of its certificate files (a
  folder holding a single file opens it directly), or "Other source" to enter a file path,
  an HTTPS URL, a host[:port] (port 443 by default; HTTPS and SQL Server are tried at the same
  time, the first answer wins) or a
  SQL Server instance ("server\instance", port asked to the SQL Server Browser, or "server,port").
  For a server, the certificate it presents to its clients is shown (no login needed).
  Every list has Back and Exit. PEM (bundles included), DER, P7B and PFX/P12
  (password asked when needed) are supported; when the source holds several certificates,
  the one to view is chosen in a list ordered from the leaf to the root.
  Displayed: subject, SAN, issuer, serial, validity (days left), SHA1/SHA256 fingerprints,
  public key, signature algorithm, key usages, basic constraints, template, SKI/AKI,
  CDP/AIA/OCSP URLs, private key presence, and the chain check on this computer.
  The SAN are listed one per line, grouped by type. From the displayed certificate you can
  create a new certificate or only a CSR (subject and SAN pre-filled), copy the DNS / IP SAN
  to the clipboard (one per line, as the request form expects them), open it in the Windows
  certificate viewer or decode it fully with OpenSSL.
- "Import from existing certificate" now also accepts a PFX (password asked), a P7B or a
  PEM bundle (the leaf certificate is used).
- "Change the certificate of an RDS server" moved to a "Change the certificate of an application
  server" sub-menu, which also holds:
- Added "SQL Server": renews the TLS certificate of a SQL Server instance. The instances of the
  server are detected (configured certificate, certificate presented on the network, restart
  pending), the certificate comes from the same choices as for RDS (renewal, new request,
  existing PFX), then it is prepared without interruption: import in LocalMachine\My, read access
  to the private key for the service account, thumbprint in the instance configuration. The
  instance is restarted now or later, as chosen (SQL Server reads its certificate at startup),
  and the certificate presented after the restart is checked. Encryption settings
  (ForceEncryption...) are never changed. Server side work in the new PSSomeMSSqlThings module.
- Fixed: a host:port ("server.lan:443") was refused when importing or viewing a certificate,
  and the certificate name was not extracted from a "<name>_<date>" working folder (the whole
  folder name was used for the files) - both came from the DNS regex of PSSomeDataThings.

2.8 (2026-11-12):
- Added an expiring-certificate report with template inclusion/exclusion filters, bounded
    history lookup based on template validity, renewal deduplication by CN/SAN, a prefilled
    PKI request workflow, and Excel-friendly CSV export.
- Added NetScaler ADC certificate discovery through a dedicated read-only Nitro module,
    available under the application server certificate menu.

2.9 (2026-11-13):
- Added a parameter form before running the expiring-certificate report: days ahead and
    template inclusion/exclusion filters are prefilled from the saved configuration and can
    be changed for that execution without saving them. Invalid values retain the entered data.
- Added online CRL/OCSP revocation checks to the report: confirmed revoked certificates are
    excluded, while inconclusive checks remain visible as Unknown. The list shows the status,
    and CSV exports include both the revocation status and details.
- Selecting an expiring certificate now displays its details and CA request metadata before
    offering renewal, CSR-only generation, Windows viewer and OpenSSL actions. The report is
    loaded once; returning from the details or exporting CSV does not query the PKI again.
- Simplified the report table to CN, SAN, expiry date, days remaining, revocation status and
    template. CN and SAN remain separate columns, with AutoWidth truncation applied to SAN.
    Display column selection preserves all record properties for the details and CSV export.
- Improved table sizing in narrow consoles: dates use the local short date format when needed,
    column widths are recalculated, and rightmost columns are hidden if their headers cannot fit.
    AutoWidth no longer receives a negative width, and dates and numbers are truncated correctly.
    These display changes do not modify source objects or exported report data.
- Added proportional vertical scrollbars to multi-line text boxes when content exceeds the
    visible line count, with a stable control height and support for existing keyboard navigation.
- Fixed the missing RevocationDetails property that prevented report generation.
- Fixed Exit in the expiring-certificate report: the action object is returned to the main menu,
    which remains responsible for exiting the application.

2.10 (2026-11-16):
- Added an In PFX column to the certificate viewer: certificate fingerprints are compared
    with the actual PFX contents, independently of private key presence. Certificates found
    outside the file while completing its chain are displayed as not included.
- PFX files containing a single certificate also show the certificate selection list.
    Complementary certificates loaded for display are released when leaving the viewer.
- Fixed "View a certificate" when no working folder contains certificate files: the selector
    now accepts empty collections, keeping Other source, Back and Exit available.

2.11 (2026-11-18):
- Added a SQL Server deployment prompt for private-key exportability. The default keeps the
    installed machine key non-exportable; users can explicitly allow export when required.
    The SQL service account retains read access in either case.
- Added a PKI health report covering AD CA inventory, DNS, CA certificate validity, published
    templates, CRLs in AD, CRL distribution point downloads, expiry windows and RSA signatures.
    Healthy status cells are green and Critical status cells red; NotApplicable stays uncolored.
- The health report orders Critical, Warning, Healthy and NotApplicable findings, and colors
    Warning status cells yellow.
- Added "Push a certificate to a remote computer": imports a PFX into LocalMachine\My with
    private-key export disabled, adds intermediates to LocalMachine\CA, and grants Read access
    to one or more target-resolvable accounts or groups. Root certificates are not trusted.
- Added target-side identity resolution and confirmation before the remote certificate import.

2.12 (2026-11-23):
- Added RDP listener certificate inspection: `host:3389` probes direct TLS, SQL Server and RDP concurrently; `rdp://host[:port]` selects RDP directly (3389 by default). Reads the certificate from RDP TLS negotiation without sending credentials.
- Added TLS diagnostics to network certificate viewing: tests TLS 1.0 through 1.3 over the detected direct TLS, SQL Server/TDS or RDP transport, using a separate connection for each version.
- Refactored PKI health checks into dedicated functions for CA metadata, certificates and CRLs.
- Restored discovery of active CA CRL distribution points and Delta CRLs from Freshest CRL URLs.
    Unreferenced AD CDP publications are not treated as active endpoints.
- Added NextPublish and publication-window monitoring for base and Delta CRLs: Warning after
    25% of the NextPublish-to-NextUpdate window has elapsed, Critical after 50%. When the
    window is unavailable, remaining-validity thresholds are used instead.
- Added CRL signature verification against matching CA certificates, including renewed CA
    certificates with the same subject. CRL dates are shown in local time in the health report.

3.0 (2026-12-02):
- Added a "Nameshield" menu under External PKI (OTE or Production):
  - "View certificates" lists the certificates of the account and opens the selected one in the
    certificate viewer (details, chain check, CSR or renewal from it...).
  - "Order a certificate": choose an orderable product, its duration, contacts and organization,
    enter the subject and SAN (checked against the product limits), then the key and CSR are
    generated in a working folder and the order is sent. Production orders need an explicit
    confirmation. The order is saved in CertInfo.json.
  - "Retrieve an ordered certificate" waits for delivery, saves the certificate, its intermediate
    and root, then builds the PFX.
- PFX creation asks whether to continue without the root when it cannot be found.
- Reorganized the main menu into Internal PKI, External PKI and Deploy a certificate.
    Internal PKI groups AD CS workflows and reports; External PKI contains Nameshield.
    Remote-computer imports are grouped with RDS and SQL Server deployment. NetScaler
    certificate checks remain available with an explicit read-only inspection label.
- Certificate viewing, export/conversion and settings remain directly accessible.
- New Certificate Request is also available directly from the main menu, independently
    of the Internal PKI advanced workflow.
- Moved project-specific functions into categorized Project_UDF subfolders, one file per function.
- Added generic schema-based JSON configuration editing with validation, typed values and
    configuration reference replacement only after successful saving.
- Reused Format-ListCustom for details with optional empty-property filtering, and made
    textbox script validation take precedence over regex validation.

3.1 (2026-12-03):
- Added "ESXi host (standalone)" under Deploy a certificate: replaces the SSL certificate of a
  standalone ESXi host through its SOAP API (no PowerCLI). The way depends on the host version:
  - ESXi 8.0 Update 3 or later: the usual choices (renewal, new PKI request, existing PFX); the
    private key and the certificate are sent to the host, whose services use it at once.
  - Older hosts: the host generates its key and a CSR (the key never leaves it), the CSR is
    signed by the internal PKI (CA and template chosen), the certificate is installed, then the
    management agents must be restarted (DCUI or SSH). The request is saved in CertInfo.json.
- New ESXi certificate functions in PSSomeVMwareThings: Get-ESXiHostCertificate,
  New-ESXiCertificateSigningRequest, Set-ESXiHostCertificate. PSSomeAPIThings is now loaded
  (needed by PSSomeVMwareThings for self-signed host certificates).
- "Sign a provided CSR" now shares its PKI signing steps with the ESXi deployment.
- Fixed on Windows PowerShell 5.1: a PFX without password could not be created, and the private
  key of such a PFX could not be extracted (PSSomeCertificatesThings).
- Remote certificate deployment can copy private-key access accounts from another certificate
    on the target machine whose template is published by the enterprise PKI, or accept accounts
    entered manually, or keep the default permissions. Added ACLs are limited to Read and verified;
    broader existing rights or explicit Read denials stop the installation.
- Yes/No confirmation dialogs can display an ordered summary object above the question, with
    titled separators, for clearer review of deployment details.

3.2 (2026-12-15):
- Added deployment to legacy APC Network Management Cards through the P15 certificate format.
    The workflow probes the card and firmware, checks and pins the SSH host key, uses the PKI P7B
    chain when it matches the selected leaf certificate, and builds the APC P15 container.
    Choose to upload the P15 by SCP or retain it beside the PFX for a manual web upload; the
    manual option displays the P15 SHA-256 fingerprint. The APC header is included by default,
    with an explicit diagnostic option to omit it. Upload and interface restart require separate
    confirmations, and HTTPS is checked afterwards.
- Improved APC P15 metadata to include the certificate chain, cryptlib implicit-trust attribute
    and PKCS#15 key identifiers.
- Handled certificates issued immediately during PKI submission without resubmitting the request;
    also retrieves a certificate if a resubmit reports failure after the CA has issued it.

3.3 (2026-12-15):
- Added "Trellix ePO console" under Deploy a certificate: replaces the HTTPS certificate of the ePO
  console (port 8443) without the console page "Server Certificate", whose PKCS#1 key file is not
  needed. On the server (PowerShell remoting), the key and certificate of the PFX replace the key
  entry of the Tomcat keystore (Server\keystore\server.keystore, same alias, other entries kept)
  with the keytool of the ePO JRE; the keystore password is read from server.xml and never leaves
  the server. The previous keystore is saved beside it (server.keystore.<date>.bak). After the
  restart of the Application Server service (now or later, as chosen; the agents are not affected),
  the certificate presented by the console is checked, and the previous keystore is put back
  automatically when the new certificate does not come. A backup can also be restored from the menu.
  Server side work in PSSomeTrellixThings (Get-EPOConsoleCertificate, Set-EPOConsoleCertificate,
  Restore-EPOConsoleCertificate, Restart-EPOApplicationServer), now loaded by the script.
- Fixed PKCS#1 private key export with OpenSSL 3 (Export / Convert, "PEM PKCS1"): the key was
  written as PKCS#8 ("BEGIN PRIVATE KEY"). The header of the exported key is now checked.
- Deploy a certificate (all targets): new choice "Generate a new certificate (blank form)" when a
  current certificate exists. Only the server name is filled in, for instance to replace a
  self-signed certificate holding wrong information without clearing every field by hand.

3.4 (2026-12-18):
- New "Reporting" menu grouping the reports: expiring AD CS certificates, PKI health, Nameshield
  certificates, SQL Server certificates from a CMS (all instances / expiring soon) and the NetScaler
  certificate check (moved here from Deploy; the other entries remain in their original menus).
- SQL Server CMS certificate reports: reads the registered servers of a Central Management Server,
  retrieves each instance TLS certificate (HOST, HOST\INSTANCE, HOST,PORT and HOST\INSTANCE,PORT
  formats; real port found through SQL Browser is reported) and flags Expired, Expiring, SelfSigned,
  WrongTemplate, Unreachable and DnsFailed. Table with Instance, Port, Subject, SAN, expiry,
  template and status; CSV export with all CMS columns (group, path, description) to spot
  instances kept in disabled folders.
- New settings SqlCmsServer and SqlCertificateTemplate (empty template disables the template check).
- Get-SqlInstanceHostName handles ",port"; Get-CertificateFromSqlServer returns the resolved port.
- Write-CertificateToHost now uses the CLIDialog framework (adaptive separators) and certificate
  viewers wait for a keypress (Invoke-Pause) so the certificate stays visible in small windows.
- CSV exports are written as UTF-8 with BOM (accents correctly displayed in Excel).
- After a CSV report is generated, a menu (Save-ReportCsv_CLI) offers to open the file, open its
  folder, copy its path or go back to the report list; shared by the AD CS, PKI health, SQL CMS
  and NetScaler reports.

3.5 (2026-12-21):
- Added "Create PFX from files" to the main menu. The existing working-folder workflow remains
  under Internal PKI > Advanced certificate generation > Create PFX.
- Enter a friendly name, a private key, separate key and PFX passwords and one certificate path
  per line. The chain is rebuilt in any order, optionally using Windows stores for missing issuers.
  Paths copied from Explorer may include double quotes.
- Specify a new .pfx file or an existing folder to create <friendly name>.pfx without overwriting
  an existing file. Empty password fields are accepted and OpenSSL export errors are reported.
- For password-protected files, "Compatibility" offers 3DES/SHA-1 for Windows Server 2016 and
  earlier instead of the default AES-256/SHA-256.
- PFX and CSV exports share Show-CLIDialogGeneratedFile in PSSomeCLIThings. The menu offers to
  open the file, show it in Explorer, copy its path or go back. The initial selection is the
  folder for PFX files and the file itself for CSV reports.

#>
#endregion Release notes

$OpenSSLPath = Get-OpenSSLLocation

if (-not (Test-Path -Path $OpenSSLPath -PathType Leaf)) {
    throw "OpenSSL not found"
}

$ScriptConfig = Get-ThisScriptConfig

$mExit = New-MenuAction -Text "&Exit" -Exit
$mBack = New-MenuAction -Text "&Back" -Back

$aOtherMenuItems = @(
    $mBack
    $mExit
)

$Menu = New-Menu -Text "What do you want to do?" -Content @(
    New-Menu -Text "&New Certificate Request" -Content @(
        New-MenuItem -Text "Specify items (recommended)" -Recommended -Content { New-CSR_CLI -OpenSSLPath $OpenSSLPath -ItemsMode | Out-Null }
        New-MenuItem -Text "Specify DN" -Content { New-CSR_CLI -OpenSSLPath $OpenSSLPath | Out-Null }
        New-MenuItem -Text "I&mport from existing certificate" -Content { Invoke-ImportCSRFlow_CLI -OpenSSLPath $OpenSSLPath | Out-Null }
    ) -OtherMenuItems $aOtherMenuItems -SeparatorColor Blue
    New-Menu -Text "&Internal PKI" -Content @(
        New-Menu -Text "&Create CSR, Sign with PKI and create PFX" -Content @(
            New-MenuItem -Text "Ask for &items (recommended)" -Content { New-PKISignedCertAndPFX_CLI -OpenSSLPath $OpenSSLPath -ItemsMode | Out-Null } -Recommended
            New-MenuItem -Text "Full Object &DN" -Content { New-PKISignedCertAndPFX_CLI -OpenSSLPath $OpenSSLPath | Out-Null }
            New-MenuItem -Text "I&mport from existing certificate" -Content { Invoke-ImportCertFlow_CLI -OpenSSLPath $OpenSSLPath | Out-Null }
        ) -OtherMenuItems $aOtherMenuItems -SeparatorColor Blue
        New-MenuItem -Text "Sig&n a provided CSR" -Content { Invoke-SignCSR_CLI | Out-Null }
        New-Menu -Text "&Advanced certificate generation" -Content @(
            New-Menu -Text "&New Certificate Request" -Content @(
                New-MenuItem -Text "Specify items (recommended)" -Recommended -Content { New-CSR_CLI -OpenSSLPath $OpenSSLPath -ItemsMode | Out-Null }
                New-MenuItem -Text "Specify DN" -Content { New-CSR_CLI -OpenSSLPath $OpenSSLPath | Out-Null }
                New-MenuItem -Text "I&mport from existing certificate" -Content { Invoke-ImportCSRFlow_CLI -OpenSSLPath $OpenSSLPath | Out-Null }
            ) -OtherMenuItems $aOtherMenuItems -SeparatorColor Blue
            New-MenuItem -Text "&Send CSR to CA" -Content { Send-CSRToCA_CLI | Out-Null }
            New-MenuItem -Text "&Issue pending certificate request" -Content { Invoke-IssueCSR_CLI | Out-Null }
            New-MenuItem -Text "&Get issued certificate" -Content { Get-IssuedCertificate_CLI | Out-Null }
            New-MenuItem -Text "&Create PFX" -Content { New-PFX_CLI -OpenSSLPath $OpenSSLPath | Out-Null }
        ) -OtherMenuItems $aOtherMenuItems -SeparatorColor Blue
        New-MenuItem -Text "Certificates e&xpiring soon" -Content { Show-ExpiringCertificates_CLI }
        New-MenuItem -Text "&PKI health report" -Content { Show-PKIHealth_CLI }
    ) -OtherMenuItems $aOtherMenuItems -SeparatorColor Blue
    New-Menu -Text "E&xternal PKI" -Content @(
        New-Menu -Text "&Nameshield" -Content @(
            New-MenuItem -Text "&View certificates" -Content { Show-NameshieldCertificates_CLI }
            New-MenuItem -Text "&Order a certificate" -Content { New-NameshieldCertificateOrder_CLI }
            New-MenuItem -Text "&Retrieve an ordered certificate" -Content { Receive-NameshieldCertificate_CLI }
        ) -OtherMenuItems $aOtherMenuItems -SeparatorColor Blue
    ) -OtherMenuItems $aOtherMenuItems -SeparatorColor Blue
    New-Menu -Text "&Deploy a certificate" -Content @(
        New-MenuItem -Text "&Push a certificate to a remote server" -Content { Push-CertificateToRemoteMachine_CLI }
        New-MenuItem -Text "&APC Network Management Card" -Content { Set-APCNmcCertificate_CLI -OpenSSLPath $OpenSSLPath }
        New-MenuItem -Text "&RDS server" -Content { Set-RDSCertificate_CLI | Out-Null }
        New-MenuItem -Text "&SQL Server" -Content { Set-MSSqlCertificate_CLI }
        New-MenuItem -Text "ESX&i host (standalone)" -Content { Set-ESXiCertificate_CLI -OpenSSLPath $OpenSSLPath | Out-Null }
        New-MenuItem -Text "&Trellix ePO console" -Content { Set-EPOCertificate_CLI -OpenSSLPath $OpenSSLPath }
    ) -OtherMenuItems $aOtherMenuItems -SeparatorColor Blue
    New-Menu -Text "&Reporting" -Content @(
        New-MenuItem -Text "Certificates e&xpiring soon (AD CS)" -Content { Show-ExpiringCertificates_CLI }
        New-MenuItem -Text "&PKI health report" -Content { Show-PKIHealth_CLI }
        New-MenuItem -Text "&Nameshield certificates" -Content { Show-NameshieldCertificates_CLI }
        New-MenuItem -Text "&SQL Server certificates (CMS, all instances)" -Content { Show-SqlCmsCertificates_CLI }
        New-MenuItem -Text "SQL Server certificates expiring soon (&CMS)" -Content { Show-SqlCmsCertificates_CLI -ExpiringOnly }
        New-MenuItem -Text "N&etScaler ADC certificate checks" -Content { Show-NetScalerCertificateCheck_CLI }
    ) -OtherMenuItems $aOtherMenuItems -SeparatorColor Blue
    New-MenuItem -Text "&View a certificate" -Content { Show-Certificate_CLI -OpenSSLPath $OpenSSLPath }
    New-MenuItem -Text "Create &PFX from files" -Content { New-PFXFromFiles_CLI -OpenSSLPath $OpenSSLPath }
    New-MenuItem -Text "Export / &Convert certificate" -Content { Convert-Certificate_CLI -OpenSSLPath $OpenSSLPath | Out-Null }
    New-MenuItem -Text "&Settings" -Content { Edit-ScriptConfig -Config ([ref]$ScriptConfig) }
) -OtherMenuItems $mExit -SeparatorColor Blue

Invoke-Menu -Menu $Menu
