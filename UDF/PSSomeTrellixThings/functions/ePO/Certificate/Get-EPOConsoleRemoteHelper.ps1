function Get-EPOConsoleRemoteHelper {
    <#
    .SYNOPSIS
        Returns the PowerShell code run on the ePO server by the console certificate functions (internal)

    .DESCRIPTION
        The console certificate functions (Get-EPOConsoleCertificate, Set-EPOConsoleCertificate,
        Restore-EPOConsoleCertificate, Restart-EPOApplicationServer) work on the ePO server through
        a PowerShell remoting session. The helper functions they share cannot be called remotely
        from this module, so their code is returned as text; each remote script block dot-sources it
        first. It defines:
        - Get-EpoConsoleConfig: finds the ePO installation (registry), reads the HTTPS connector of
          the console in Server\conf\server.xml (id "orion.server.https", Tomcat 8.5+ SSLHostConfig /
          Certificate elements, or the older Connector attributes), and returns the keystore path,
          type, password, key alias and key password, the keytool of the ePO JRE and the Tomcat
          service (the "Application Server" service). The password stays on the server: the public
          functions never return it.
        - Invoke-EpoKeytool: runs the keytool of the ePO JRE in English (the output is parsed) and
          returns its exit code and output. Passwords are given to keytool through environment
          variables (-storepass:env) so they never appear on a command line.
        - Get-EpoKeystoreEntry: lists the entries (alias, type) of a keystore.
        - Export-EpoKeystoreCertificate: returns the DER bytes of the certificate of an entry.

    .OUTPUTS
        [string]. PowerShell code.

    .EXAMPLE
        Invoke-Command -Session $s -ArgumentList (Get-EPOConsoleRemoteHelper) -ScriptBlock {
            param($Helper) . ([scriptblock]::Create($Helper)); Get-EpoConsoleConfig | Select-Object KeystorePath
        }

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0

        CHANGELOG:

        Version 1.0.0 - 2026-12-15 - Loïc Ade
            - Initial release
    #>
    [CmdletBinding()]
    [OutputType([string])]
    Param()
    return @'
function Get-EpoConsoleConfig {
    # Installation and Tomcat folders: the 32-bit registry view holds TomcatFolder, the 64-bit one
    # a long InstallFolder; the short (8.3) paths of the 32-bit view work as well
    $sInstall = $null; $sServer = $null
    foreach ($sKey in 'HKLM:\SOFTWARE\Network Associates\ePolicy Orchestrator', 'HKLM:\SOFTWARE\WOW6432Node\Network Associates\ePolicy Orchestrator') {
        $oKey = Get-ItemProperty -LiteralPath $sKey -ErrorAction SilentlyContinue
        if (-not $oKey) { continue }
        if (-not $sInstall -and $oKey.InstallFolder) { $sInstall = [IO.Path]::GetFullPath(([string]$oKey.InstallFolder).TrimEnd('\', '/') + '\') }
        if (-not $sServer -and $oKey.TomcatFolder) { $sServer = [IO.Path]::GetFullPath([string]$oKey.TomcatFolder) }
    }
    if (-not $sInstall) { throw 'Trellix ePolicy Orchestrator is not installed on this computer (registry key not found).' }
    if (-not $sServer -or -not (Test-Path -LiteralPath $sServer)) { $sServer = Join-Path $sInstall 'Server' }
    $sServerXml = Join-Path $sServer 'conf\server.xml'
    if (-not (Test-Path -LiteralPath $sServerXml)) { throw "Tomcat configuration not found: $sServerXml" }

    # HTTPS connector of the console
    $oXml = [xml][IO.File]::ReadAllText($sServerXml)
    $oConnector = $oXml.SelectSingleNode("//Connector[@id='orion.server.https']")
    if (-not $oConnector) { $oConnector = $oXml.SelectSingleNode("//Connector[@SSLEnabled='true']") }
    if (-not $oConnector) { throw "No HTTPS connector found in $sServerXml." }
    $aCertificates = @($oConnector.SelectNodes('SSLHostConfig/Certificate'))
    $oCertificate = if ($aCertificates.Count -gt 1) { @($aCertificates | Where-Object { $_.GetAttribute('type') -in '', 'RSA' })[0] } elseif ($aCertificates.Count -eq 1) { $aCertificates[0] }
    if ($oCertificate) {
        $sFile = $oCertificate.GetAttribute('certificateKeystoreFile'); $sPassword = $oCertificate.GetAttribute('certificateKeystorePassword')
        $sType = $oCertificate.GetAttribute('certificateKeystoreType'); $sAlias = $oCertificate.GetAttribute('certificateKeyAlias')
        $sKeyPassword = $oCertificate.GetAttribute('certificateKeyPassword'); $sKeyType = $oCertificate.GetAttribute('type')
    } else {
        $sFile = $oConnector.GetAttribute('keystoreFile'); $sPassword = $oConnector.GetAttribute('keystorePass')
        $sType = $oConnector.GetAttribute('keystoreType'); $sAlias = $oConnector.GetAttribute('keyAlias')
        $sKeyPassword = $oConnector.GetAttribute('keyPass'); $sKeyType = ''
    }
    if (-not $sFile) { throw "The HTTPS connector of $sServerXml has no keystore file." }
    if ($sPassword -match '\$\{') { throw 'The keystore password of server.xml is a property reference: not supported.' }
    if (-not $sPassword) { $sPassword = 'changeit' }
    if (-not $sType) { $sType = 'JKS' }
    if (-not $sKeyPassword) { $sKeyPassword = $sPassword }
    $sKeystore = if ([IO.Path]::IsPathRooted($sFile)) { $sFile } else { Join-Path $sServer $sFile }
    $sKeystore = [IO.Path]::GetFullPath($sKeystore)
    if (-not (Test-Path -LiteralPath $sKeystore -PathType Leaf)) { throw "Keystore not found: $sKeystore" }

    $sKeytool = Join-Path $sInstall 'JRE\bin\keytool.exe'
    if (-not (Test-Path -LiteralPath $sKeytool)) { throw "keytool not found: $sKeytool" }

    # Application Server service: the Tomcat of the Server folder ("...\Server\bin\tomcat9.exe //RS//...")
    $oService = Get-CimInstance Win32_Service | Where-Object { $_.PathName -match '\\Server\\bin\\tomcat\d*\.exe"?\s+//RS//' } | Select-Object -First 1
    # (values computed first: Windows PowerShell 5.1 does not parse several "if" values on one line of a hashtable)
    $sServiceName = $null; $sServiceDisplayName = $null; $sServiceState = $null
    if ($oService) { $sServiceName = $oService.Name; $sServiceDisplayName = $oService.DisplayName; $sServiceState = $oService.State }

    [pscustomobject]@{
        InstallFolder = $sInstall; ServerFolder = $sServer; ServerXml = $sServerXml
        Port = [int]$oConnector.GetAttribute('port'); ConnectorId = $oConnector.GetAttribute('id')
        KeystorePath = $sKeystore; KeystoreType = $sType; Password = $sPassword; KeyPassword = $sKeyPassword
        KeyAlias = $sAlias; KeyType = $sKeyType; Keytool = $sKeytool
        Java = Join-Path $sInstall 'JRE\bin\java.exe'
        ServiceName = $sServiceName; ServiceDisplayName = $sServiceDisplayName; ServiceState = $sServiceState
    }
}

function Invoke-EpoKeytool {
    param([string]$Keytool, [string[]]$Arguments)
    # Native error output must not stop the script (Windows PowerShell 5.1 with "Stop")
    $sPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $aOutput = @(& $Keytool '-J-Duser.language=en' '-J-Duser.country=US' @Arguments 2>&1 | ForEach-Object { "$_" })
        $iExit = $LASTEXITCODE
    } finally { $ErrorActionPreference = $sPreference }
    [pscustomobject]@{ ExitCode = $iExit; Output = ($aOutput -join "`n") }
}

function Get-EpoKeystoreEntry {
    # Lines of "keytool -list": "<alias>, <date>, <entry type>,"
    param([string]$Keytool, [string]$Path, [string]$Type, [string[]]$PasswordArguments)
    $oList = Invoke-EpoKeytool $Keytool (@('-list', '-keystore', $Path, '-storetype', $Type) + $PasswordArguments)
    if ($oList.ExitCode -ne 0) { throw "keytool cannot read ${Path}: $($oList.Output)" }
    foreach ($sLine in $oList.Output -split "`n") {
        if ($sLine -match '^(?<Alias>[^,]+), .+, (?<Type>PrivateKeyEntry|trustedCertEntry|SecretKeyEntry),\s*$') {
            [pscustomobject]@{ Alias = $Matches.Alias; Type = $Matches.Type }
        }
    }
}

function Export-EpoKeystoreCertificate {
    param([string]$Keytool, [string]$Path, [string]$Type, [string]$Alias, [string[]]$PasswordArguments, [string]$WorkFolder)
    $sFile = Join-Path $WorkFolder ([guid]::NewGuid().ToString('N') + '.cer')
    try {
        $oExport = Invoke-EpoKeytool $Keytool (@('-exportcert', '-alias', $Alias, '-keystore', $Path, '-storetype', $Type, '-file', $sFile) + $PasswordArguments)
        if ($oExport.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $sFile)) { throw "keytool cannot export the certificate of '$Alias': $($oExport.Output)" }
        return ,[IO.File]::ReadAllBytes($sFile)
    } finally { Remove-Item -LiteralPath $sFile -Force -ErrorAction SilentlyContinue }
}
'@
}
