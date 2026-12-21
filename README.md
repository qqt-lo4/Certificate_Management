# Certificate_Management

<div>
  <img src="icon.png" alt="icon" width="128" align="left" style="margin-right: 16px;" />

   A PowerShell CLI tool for managing X.509 certificates: CSR generation with OpenSSL, submission to a Windows PKI (ADCS), certificate retrieval and PFX creation, certificate viewing (files, HTTPS, SQL Server and RDP endpoints), and certificate renewal on RDS and SQL Server servers. Features an interactive wizard with back navigation for a guided experience.

  ![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-blue)
  ![Windows](https://img.shields.io/badge/Windows-10%2F11-0078D6)
  ![License](https://img.shields.io/badge/License-PolyForm%20Noncommercial-lightgrey)
</div>
<br clear="left" />

## Features

- **Guided Wizard**: Step-by-step certificate creation with back navigation at every step
- **CSR Generation**: Create Certificate Signing Requests via OpenSSL with DN or item-by-item input
- **Subject Alternative Names**: Interactive SAN input with DNS and IP validation, CN inclusion check
- **PKI Integration**: Submit CSR, issue and retrieve certificates from a Windows ADCS via ICertRequest COM
- **PFX Creation**: Merge certificate chain and private key into a PFX with OpenSSL
- **Advanced Mode**: Individual access to each step (CSR, submit, issue, retrieve, PFX)
- **Sign a Provided CSR**: Review a CSR sent by someone else, choose CA and template, get the signed certificate and chain (no PFX: the private key stays with the requester)
- **Export / Convert**: Convert a PFX to PFX, PEM (combined or separate) or DER; an unencrypted private key always ends up in a password-protected ZIP
- **Certificate Viewer**: Inspect a certificate from a file (PEM, DER, P7B, PFX), an HTTPS or RDP URL, a host or a SQL Server instance, with chain check, then create a new certificate from it
- **RDS Certificate Deployment**: Push a PFX to a Remote Desktop Services server (Connection Broker roles or standalone RDP listener)
- **SQL Server Certificate Renewal**: Renew the TLS certificate of a SQL Server instance, prepared without interruption, restart now or later
- **APC NMC Certificate Deployment**: Build a legacy P15 certificate for an APC Network Management Card, with an adjacent PKI P7B chain when available; upload by SCP or retain for manual web upload
- **ESXi Certificate Replacement**: Replace the SSL certificate of a standalone ESXi host through its SOAP API (no PowerCLI); host-generated key on older hosts, your own key and PFX on ESXi 8.0 U3 or later
- **Trellix ePO Console Certificate**: Replace the HTTPS certificate of the ePO console through the Tomcat keystore of the server (no PKCS#1 key file to upload), with a backup, a check after the restart and an automatic rollback
- **Expiring Certificates**: Browse certificates approaching expiration, start a prefilled PKI request, or export the list to an Excel-friendly CSV
- **NetScaler Certificate Checks**: Discover SSL virtual servers through the Nitro API and inspect certificates presented by candidate endpoints
- **Configurable**: CA/template selection filters plus independent report template include/exclude filters and expiry window

## Requirements

- Windows 10/11
- PowerShell 5.1 or later
- OpenSSL (included in `tools/OpenSSL-Win64/`) and 7-Zip (included in `tools/7-Zip/`)
- Access to a Windows ADCS Certificate Authority
- Active Directory module (for CA and template discovery)
- For RDS and SQL Server renewal: WinRM access and administrator rights on the target server
- For ESXi: HTTPS access to the host and an account with the Certificate.Manage privilege (root)
- For Trellix ePO: WinRM access and administrator rights on the ePO server, and HTTPS access to the console port (8443 by default) to check the presented certificate

## Quick Start

```powershell
.\Certificate_Management.ps1
```

The main menu offers:
1. **New Certificate Request** - Generate a CSR from individual fields, a full DN or an existing certificate, for an internal or external CA; also available under **Internal PKI > Advanced certificate generation**
2. **Internal PKI** - Full guided CSR/signing/PFX workflow, signing a provided CSR, advanced generation steps, certificates expiring soon and the PKI health report
3. **External PKI** - **Nameshield**: view certificates, order a certificate or retrieve an ordered certificate
4. **Deploy a certificate** - Push a certificate to a remote server, deploy to an APC Network Management Card, RDS, SQL Server, a standalone ESXi host or the Trellix ePO console, or inspect NetScaler ADC certificates
5. **View a certificate** - Display the details of a certificate
6. **Create PFX from files** - Enter the friendly name, private key and password, then one certificate path per line in any order. **Other certificates** enables lookup of missing issuers in Windows stores. Enter a new `.pfx` file path or an existing folder to create `<friendly name>.pfx` there. Paths copied from Windows Explorer may include double quotes. Existing files are not overwritten. After creation, press Enter to show the PFX in Explorer, or choose to open the file, copy its path or go back. The working-folder workflow remains under **Internal PKI > Advanced certificate generation > Create PFX**.
   - **Compatibility** - For password-protected PFX files, leave **Legacy Windows** unchecked for AES-256/SHA-256 (Windows Server 2019 and later, Windows 11). Select it for [older Windows importers](https://learn.microsoft.com/en-us/troubleshoot/windows-server/certificates-and-public-key-infrastructure-pki/cannot-import-aes256-sha256-encrypted-pfx-certificate) such as Server 2012, 2012 R2 or 2016 that require 3DES/SHA-1. Without an output password, the private key is not encrypted.
7. **Export / Convert certificate** - Convert a PFX to other formats
8. **Settings** - Configure selection and report filters

Under **Internal PKI**, **Certificates expiring soon** lets you set report parameters, select a certificate to view its details and CA request metadata, then choose renewal, CSR-only generation, Windows viewer or OpenSSL. CSV export and returning from a detail view reuse the loaded report without querying the PKI again. **PKI health report** checks CA discovery, DNS, CA certificate validity, published templates, CRLs in AD and CRL distribution point endpoints, with CSV export.

Under **Deploy a certificate**, **Push a certificate to a remote server** imports a non-exportable PFX into LocalMachine\My. Choose to copy private-key access accounts from another certificate on the target machine whose template is published by the enterprise PKI, enter accounts manually, or keep the default permissions. Added ACLs grant Read only; broader existing rights or explicit Read denials stop installation. A titled confirmation dialog displays the target, certificate and access settings before deployment. SQL Server private-key export is disabled by default and can be explicitly allowed during deployment.

**NetScaler ADC certificate checks** is also available under **Deploy a certificate**, but performs read-only inspection, not deployment. It requires the ADC HTTPS management URL and a read-only Nitro API credential; the script discovers candidate SSL vServers, SNI bindings and explicit Content Switching host rules.

**APC Network Management Card deployment** targets the legacy P15 workflow. It checks the detected card method, pins the SSH host key, and includes the matching P7B chain when available. Choose SCP upload or retain the generated P15 beside the PFX for manual upload; the manual file contains private-key material and should be handled accordingly.

The expiry report uses `ReportTemplateFilter`, `ReportTemplateExcludeFilter` and `ReportDaysAhead` in `input/config.json`. Empty inclusion filter means all templates; excluded templates are removed from both history-window calculation and results. The CSV uses semicolon delimiters for Excel in French regional settings.

## Certificate Viewer

1. **Source** - Choose a working folder, then one of its certificate files (opened directly when the folder holds only one), or **Other source** to enter:
   - a file path or an HTTPS URL
   - `rdp://host[:port]` (port 3389 by default): RDP
   - `host[:port]` (port 443 by default): direct TLS, SQL Server and RDP are tried at the same time, the first answer wins; use `host:3389` for the default RDP port
   - `server\instance` (the port is asked to the SQL Server Browser) or `server,port`: SQL Server

   For a server, the certificate it presents to its clients is shown (no login needed). RDP uses TLS negotiation, including CredSSP, without sending credentials; standard RDP security without TLS does not present a TLS certificate. Every list offers **Back** and **Exit**
   Network sources also offer TLS diagnostics: TLS 1.0 through 1.3 are tested on separate connections using the detected direct TLS, SQL Server/TDS or RDP transport. Failures can reflect local Schannel policy. The certificate signature is shown, not the TLS handshake signature; cipher-suite names depend on the .NET runtime.
   - Supported files: PEM (bundles included), DER/CER/CRT, P7B, PFX/P12 (the password is asked when needed), and P15 containing directly embedded X.509 certificates, including APC P15 files
   - P15 viewing reads certificates only; encrypted or externally referenced certificate objects and key-only P15 files are not supported. Private keys are not decrypted or imported.
   - When the source holds several certificates, choose the one to view (listed from the leaf to the root)
2. **Details** - Subject, SAN (one per line, grouped by type), issuer, serial number, validity (days left), SHA1 / SHA256 fingerprints, public key, signature algorithm, key usages, basic constraints, template, SKI / AKI, CDP / AIA / OCSP URLs, private key presence
3. **Chain check** - The chain is built on this computer (revocation checked online) and each problem is shown
4. **Actions** - Create a new certificate or only a CSR from it (subject and SAN pre-filled), copy the DNS / IP SAN to the clipboard, open it in the Windows certificate viewer, or show the full OpenSSL decoding

## RDS Certificate Deployment

1. **Server** - Enter the RDS server (in a broker deployment, enter the Connection Broker)
2. **Connection** - A PSSession is opened with the provided credentials
3. **Current state** - The deployment mode is detected and the certificates in use are displayed
4. **Certificate source** - Choose one of:
   - **Renew with the same parameters**: subject and SAN of the current certificate; CA and template reused from the last request made for that CN in the working folders (asked if none). Only the private key password is asked.
   - **Generate a new certificate**: the usual PKI wizard, pre-filled from the current certificate
   - **Generate a new certificate (blank form)**: the same wizard with only the server name filled in (e.g. to replace a self-signed certificate with wrong information)
   - **Use an existing PFX**: from the working folders or any path (its password is asked)
5. **Checks** - Expiration and server name vs SAN are verified (warnings only)
6. **Roles** - Broker mode only: choose RD Gateway, RD Web Access, RD Publishing and/or RD Redirector
7. **Deployment** - After confirmation, the certificate is applied and the new state is displayed

In broker mode, the tool calls the `RDManagement` commands through the broker's `Microsoft.Windows.ServerManagerWorkflows` endpoint (the one Server Manager uses), opened directly from your workstation. Unlike `Get-RDCertificate` / `Set-RDCertificate` run in a remote session, this needs no CredSSP or delegation.

In standalone mode (no Connection Broker), the certificate is imported in `LocalMachine\My`, NETWORK SERVICE gets read access to the private key, and the certificate is bound to the `RDP-tcp` listener.

## SQL Server Certificate Renewal

1. **Server** - Enter the SQL Server computer; a PSSession is opened (administrator rights)
2. **Instances** - The instances are detected, with the configured certificate and the one presented on the network (a difference means a restart is pending); choose the instance to update
3. **Certificate source** - Same choices as for RDS: renew with the same parameters, generate a new certificate, or use an existing PFX
4. **Checks** - Expiration, chain, server name in the SAN, Server Authentication usage (warnings only)
5. **Preparation, without interruption** - Import in `LocalMachine\My`, read access to the private key for the service account (without it the instance cannot start), thumbprint written in the instance configuration
6. **Restart** - Now (connections are cut, then the certificate presented is checked) or later (the new certificate is used at the next restart of the service)

The encryption settings (ForceEncryption...) are never changed: only the certificate is renewed. SQL Server reads its certificate at startup, so a restart of the instance is always needed for the new certificate to be used.

## ESXi Certificate Replacement

For a standalone ESXi host, through the host SOAP API (`HostCertificateManager`), without PowerCLI:

1. **Host** - Enter the host and an account with the Certificate.Manage privilege (root). The current certificate may be self-signed: it is not checked for the connection
2. **Current state** - Version, configured certificate, certificate presented on HTTPS and SAN
3. **Certificate**, depending on the host version:
   - **ESXi 8.0 Update 3 or later**: same choices as for RDS (renewal, new PKI request, existing PFX). The private key and the certificate are sent to the host (`ProvisionServerPrivateKey`, `InstallServerCertificate`) and its services use the certificate at once (`NotifyAffectedServices`)
   - **Older hosts**: the host generates its key and a CSR from the subject you enter (the key never leaves the host); the CSR is shown (warning when it has no SAN), signed by the internal PKI (CA and template chosen), then installed. The request is saved in `CertInfo.json`
4. **Checks** - Expiration, chain, host name in the SAN, Server Authentication usage (warnings only)
5. **Result** - On 8.0 U3 or later, the certificate presented afterwards is checked. On older hosts, restart the management agents (DCUI: Troubleshooting Options > Restart Management Agents, or `/etc/init.d/hostd restart` over SSH); virtual machines keep running

The trusted CA list of the host is not changed.

## Trellix ePO Console Certificate

The ePO console (HTTPS, port 8443 by default) is served by the Tomcat of ePO. Its certificate is the private key entry of `Server\keystore\server.keystore` (JKS, alias `mykey`), named by the HTTPS connector of `Server\conf\server.xml`. The console page "Server Certificate" asks for a PKCS#1 private key (`-----BEGIN RSA PRIVATE KEY-----`, not encrypted); this menu does not need it:

1. **Server** - Enter the ePO server; a PSSession is opened (administrator rights)
2. **Current state** - Console URL, keystore, certificate in the keystore and certificate presented by the console, Application Server service, ePO JRE, backups
3. **Action** - Deploy a new certificate, or restore a backup (when there is one)
4. **Certificate** - Same choices as for RDS (renewal, new PKI request, existing PFX); an internal Orion certificate is not renewed through the PKI. The key must be RSA (the console connector is declared for RSA)
5. **Keystore** - On the server, the key entry is replaced by the key and certificate of the PFX (same alias, other entries such as the Orion CA kept) with the keytool of the ePO JRE. The keystore password is read from `server.xml` and never leaves the server. The previous keystore is saved as `server.keystore.<date>.bak`
6. **Restart** - Now or later. Only the Application Server service (`EPOTOMCATSRV5100` on ePO 5.10) is restarted; the agents (Apache) are not affected. The console is unavailable for a few minutes
7. **Check** - The certificate presented by the console is checked for up to 10 minutes; when the new one does not come, the previous keystore is put back and the service restarted again

The certificates used by the agents (`Apache2\conf\ssl.crt`) and the internal Orion certificates are not touched.

## Workflow

1. **Certificate Object** - Enter the Distinguished Name (item-by-item or full DN format)
2. **Subject Alternative Names** - Add DNS names and IP addresses
3. **Certificate Authority** - Select from discovered ADCS CAs
4. **Certificate Template** - Select from published templates
5. **Private Key Password** - Set an optional password for the private key
6. **File Names** - Choose a friendly name for output files
7. **Submit, Issue, Retrieve** - Automated PKI interaction via ICertRequest
8. **PFX Generation** - Merge into a PKCS#12 file

## Project Structure

```
Certificate_Management/
├── Certificate_Management.ps1    # Main script
├── input/                        # Configuration files
│   └── config.json               # CA and template filters
├── tools/
│   ├── 7-Zip/                    # 7-Zip binaries (password-protected exports)
│   └── OpenSSL-Win64/            # OpenSSL binaries
├── working/                      # Generated certificates
├── UDF/                          # PowerShell modules
│   ├── PSSomeActiveDirectoryThings/
│   ├── PSSomeAPIThings/          # Web request helpers (self-signed certificates)
│   ├── PSSomeAuthThings/
│   ├── PSSomeCertificatesThings/ # OpenSSL, CSR, PKI functions
│   ├── PSSomeCLIThings/          # CLI dialog framework
│   ├── PSSomeCoreThings/         # Core utilities
│   ├── PSSomeDataThings/         # Data validation, regex
│   ├── PSSomeFileThings/         # 7-Zip archives, safe file names
│   ├── PSSomeMSSqlThings/        # SQL Server instances, certificate read and renewal
│   ├── PSSomeNetworkThings/      # Network utilities
│   ├── PSSomeRDSThings/          # RDS certificate read / deployment
│   ├── PSSomeTrellixThings/      # Trellix ePO: console certificate (and API, database, agents)
│   └── PSSomeVMwareThings/       # ESXi / vCenter APIs, ESXi certificate replacement
├── Project_UDF/                  # Project-specific functions
├── LICENSE
└── README.md
```

## Configuration

The `input/config.json` file allows filtering CA and template lists using regex patterns:

```json
{
    "CAFilter": "MyCA",
    "TemplateFilter": "WebServer|CustomTemplate"
}
```

These filters can also be edited from the **Settings** menu.

## Release Notes

### 3.5 (2026-12-21)
- Added **Create PFX from files** to the main menu without moving the existing working-folder workflow. The form accepts separate key and PFX passwords, quoted paths and certificate files in any order, with optional Windows store lookup for missing issuers.
- Choose a new `.pfx` path or an existing folder to create `<friendly name>.pfx` without overwriting an existing file. Empty password fields are accepted and OpenSSL export errors are reported.
- Added **Compatibility** for password-protected PFX files: AES-256/SHA-256 by default or 3DES/SHA-1 for Windows Server 2016 and earlier.
- PFX and CSV exports now share `Show-CLIDialogGeneratedFile`. Press Enter to show the PFX in Explorer or open the CSV report. Both menus also offer to copy the path or go back.

### 3.4 (2026-12-18)
- Grouped certificate reports under **Reporting** and added SQL Server CMS reports for all instances or certificates expiring soon, with `SqlCmsServer` and `SqlCertificateTemplate` settings.
- Improved SQL Server port detection and certificate display in small consoles. CSV reports now use UTF-8 with BOM and offer a menu to open the file or its folder, copy the path or go back.

### 3.3 (2026-12-15)
- Added **Trellix ePO console** under **Deploy a certificate**: replaces the HTTPS certificate of the ePO console through the Tomcat keystore of the server (keytool of the ePO JRE, keystore password kept on the server), without the PKCS#1 key file of the console page. The previous keystore is saved beside it; after the restart of the Application Server service, the presented certificate is checked and the previous keystore is put back automatically when the new certificate does not come. Backups can be restored from the menu.
- New ePO console certificate functions in **PSSomeTrellixThings**, now loaded by the script.
- Fixed PKCS#1 private key export with OpenSSL 3 (`ConvertTo-PEMPrivateKey -Format PKCS1`, used by Export / Convert): the key was written as PKCS#8.
- Deploy a certificate (all targets): new choice "Generate a new certificate (blank form)", with only the server name filled in, to avoid clearing the fields copied from a self-signed certificate with wrong information.

### 3.2 (2026-12-15)
- Added APC Network Management Card deployment using the legacy P15 format, with SSH host-key approval, matching PKI P7B chain support, SCP upload or manual P15 retention, optional interface restart and HTTPS verification.
- Added cryptlib-style implicit-trust metadata and PKCS#15 key identifiers to APC P15 generation.
- Fixed PKI issuance handling when the CA issues during submission or between submission and resubmit; the certificate is retrieved without an unnecessary resubmit.

### 3.1 (2026-12-03)
- Added **ESXi host (standalone)** under **Deploy a certificate**: replaces the SSL certificate of a standalone ESXi host through its SOAP API, without PowerCLI. On ESXi 8.0 Update 3 or later, the usual certificate choices are used and the host takes the certificate into account at once; on older hosts, the host generates its key and CSR, the CSR is signed by the internal PKI, and the management agents must be restarted afterwards.
- New ESXi certificate functions in **PSSomeVMwareThings**; **PSSomeAPIThings** is now loaded.
- Fixed PFX creation and private key extraction with an empty password on Windows PowerShell 5.1.
- Remote certificate deployment can copy private-key access accounts from another certificate on the target whose template is published by the enterprise PKI, accept manually entered accounts, or keep default permissions. Added ACLs are limited to Read and verified; broader existing rights or explicit Read denials stop installation.
- Yes/No confirmation dialogs can display an ordered summary object between titled separators above the question.

### 3.0 (2026-12-02)
- Reorganized the main menu into **Internal PKI**, **External PKI** and **Deploy a certificate**, with certificate viewing, export/conversion and settings still directly accessible. Remote-server imports are grouped with RDS and SQL Server deployment; NetScaler remains explicitly read-only certificate inspection.
- Added **New Certificate Request** directly to the main menu for CSR generation independently of the issuing CA, while retaining the entry under **Internal PKI > Advanced certificate generation**.
- Added **Nameshield** under **External PKI**, supporting OTE and Production: view account certificates, order certificates with product, duration, contact, organization and SAN validation, then retrieve the delivered certificate and chain and build the PFX. Production orders require explicit confirmation; order information is saved in CertInfo.json.
- Moved project-specific functions out of the main script into categorized subfolders of **Project_UDF**, with one file per function; reusable modules remain under **UDF**.
- Added a generic schema-based JSON configuration editor with defaults, regex or script validation and typed values. Configuration references are updated and success is confirmed only after a successful save; cancellation and save errors leave the caller's configuration unchanged.
- Reused **Format-ListCustom** for certificate and report details, with optional filtering of null or empty properties, and made script validation take precedence over regex validation in textboxes.
- PFX creation now asks whether to continue without the root certificate when it cannot be found.

### 2.12 (2026-11-23)
- Added RDP listener certificate inspection: `host:3389` tries direct TLS, SQL Server and RDP concurrently, while `rdp://host[:port]` selects RDP directly (port 3389 by default). The certificate is read during RDP TLS negotiation without sending credentials.
- Refactored PKI health checks and improved base / Delta CRL discovery, publication-window monitoring and signature verification. CRL dates are shown in local time.

### 2.11 (2026-11-18)
- Added a PKI health report for AD CA inventory, DNS, CA certificates, templates, CRLs, publication windows and RSA signatures.
- Added remote certificate push to LocalMachine\My with private-key export disabled, intermediate certificates installed in LocalMachine\CA, and target-side account or group resolution before granting key access.
- Added an explicit SQL Server private-key exportability option; the default keeps the installed key non-exportable.

### 2.10 (2026-11-16)
- Added an **In PFX** indicator based on the actual PFX contents, independent of private-key presence.
- Improved PFX viewing and certificate cleanup, and fixed the certificate source selector when no working folder contains certificate files.

### 2.9 (2026-11-13)
- Added per-run parameters for the expiring-certificate report and online CRL/OCSP revocation checks; inconclusive results remain visible as Unknown.
- Expanded certificate details with CA request metadata and renewal / CSR / viewer actions, while reusing the loaded report for navigation and CSV export.
- Improved report table layout and narrow-console handling, and fixed revocation details and Exit behavior.

### 2.8
- Added an expiring-certificate report with template inclusion/exclusion, template-validity-bounded history lookup, renewal deduplication by CN/SAN, a prefilled PKI request workflow and Excel-friendly CSV export
- Added dynamic NetScaler ADC SSL endpoint discovery through a dedicated read-only Nitro module, under the application server certificate menu

### 2.7
- Added "View a certificate": choose a working folder then a certificate file, or enter a file path (PEM, DER, P7B, PFX), an HTTPS URL, a `host[:port]` or a SQL Server instance (`server\instance`, `server,port`). For a `host[:port]`, HTTPS and SQL Server are tried at the same time and the first answer wins. Shows the details (SAN one per line), the chain check, then lets you create a new certificate or a CSR from it, copy its DNS / IP SAN, open it in the Windows certificate viewer or decode it with OpenSSL
- Added "SQL Server" certificate renewal: instance detection, certificate prepared without interruption (import, private key access for the service account, instance configuration), restart now or later, check of the certificate presented after the restart. Encryption settings are never changed
- "Change the certificate of an RDS server" moved into a new "Change the certificate of an application server" sub-menu, next to SQL Server
- "Import from existing certificate" now also accepts a PFX, a P7B or a PEM bundle (the leaf certificate is used)
- Every list of the new menus offers Back and Exit
- Fixed: a `host:port` was refused, and the certificate name was not extracted from `<name>_<date>` working folders
- New `PSSomeMSSqlThings` module

### 2.6
- Added "Change the certificate of an RDS server": shows the current certificates, deploys a PFX on a Connection Broker (role selection) or on a standalone Session Host (RDP listener). The certificate can be renewed with the same parameters, regenerated with the PKI, or taken from an existing PFX.

### 2.5
- Added "Sign a provided CSR": review the CSR, choose the CA and the template, get the signed certificate and chain in a working folder named after the CN (no PFX)
- Added "Export / Convert certificate": PFX to PFX (with or without password), PEM combined, PEM separate or DER; an unencrypted private key is stored in a password-protected ZIP (AES-256 or ZipCrypto)

### 2.4
- Added "Import from existing certificate" under Advanced > New Certificate Request to generate a CSR only from an existing certificate

### 2.3
- First public version
- Added "Import from existing certificate" entry to pre-fill a new request from a file path, an HTTPS URL or a host[:port]
- Improved PFX creation: cert files are requested if not already present in the working folder, and missing intermediates / root are pulled from the Windows certificate stores (user and computer)

### 2.2
- UI now allows going back almost everywhere

### 2.1
- Improved DN form UI
- Replaced Read-YesNoAnswer with Invoke-YesNoCLIDialog
- Reworked the main menu

### 2.0
- CN verification against SAN
- "All in one" option (the previous menu items moved under "Advanced")
- PKI work folder is no longer hardcoded

### 1.1.1
- Replaced Get-Credential with Read-Credential to work around a bug

### 1.1
- Certificate object form can now be repeated to validate the entered values
- Option to skip the template name
- Fixed the State field (it was impossible to fill)
- Fixed the form to allow CN with stars and French accented letters in other fields

### 1.0
- Initial release

## Disclaimer

This project is not affiliated with, endorsed by, or associated with Microsoft. Active Directory Certificate Services (ADCS) is a component of Windows Server. This tool is an independent project developed to simplify certificate management workflows.

## Author

**Loic Ade**

## License

This project is licensed under the [PolyForm Noncommercial License 1.0.0](https://polyformproject.org/licenses/noncommercial/1.0.0/). See the [LICENSE](LICENSE) file for details.
