function Get-EPOConsoleCertificate {
    <#
    .SYNOPSIS
        Reads the certificate of the ePO console (HTTPS, port 8443 by default) from the ePO server

    .DESCRIPTION
        Works on the ePO server through a PowerShell remoting session. The console is served by the
        Tomcat of ePO ("Application Server" service); its certificate is the private key entry of the
        keystore named in the HTTPS connector of Server\conf\server.xml (Server\keystore\server.keystore,
        JKS, alias "mykey" on a default installation). The keystore is opened with the password of
        server.xml, on the server: the password is never returned.

        Also returns the other entries of the keystore (the Orion CA "cacert" entry...), the
        backups made by Set-EPOConsoleCertificate (server.keystore.<date>.bak), the version of the
        ePO JRE and the state of the Application Server service.

    .PARAMETER Session
        PowerShell remoting session to the ePO server (administrator rights needed).

    .OUTPUTS
        [PSCustomObject]. InstallFolder, ServerXml, Port, ConnectorId, KeystorePath, KeystoreType,
        KeyAlias, AliasConfigured, Entries (alias and type), Certificate (X509Certificate2),
        Backups (Name, Path, LastWriteTime), JavaVersion, ServiceName, ServiceDisplayName,
        ServiceState.

    .EXAMPLE
        $s = New-PSSession srv-epo.domain.lan -Credential $cred
        Get-EPOConsoleCertificate -Session $s | Select-Object Port, KeystorePath, KeyAlias, Certificate

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0

        CHANGELOG:

        Version 1.0.0 - 2026-12-15 - Loïc Ade
            - Initial release
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Runspaces.PSSession]$Session
    )
    $oResult = Invoke-Command -Session $Session -ArgumentList (Get-EPOConsoleRemoteHelper) -ErrorAction Stop -ScriptBlock {
        param($Helper)
        $ErrorActionPreference = 'Stop'
        . ([scriptblock]::Create($Helper))
        $oConfig = Get-EpoConsoleConfig
        $sWork = Join-Path $env:TEMP ('epocert_' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $sWork
        $env:EPO_KS_PASS = $oConfig.Password
        try {
            $aPassword = @('-storepass:env', 'EPO_KS_PASS')
            $aEntries = @(Get-EpoKeystoreEntry $oConfig.Keytool $oConfig.KeystorePath $oConfig.KeystoreType $aPassword)
            $sAlias = if ($oConfig.KeyAlias) { $oConfig.KeyAlias } else { @($aEntries | Where-Object Type -eq 'PrivateKeyEntry' | Select-Object -ExpandProperty Alias)[0] }
            $aRaw = if ($sAlias) { Export-EpoKeystoreCertificate $oConfig.Keytool $oConfig.KeystorePath $oConfig.KeystoreType $sAlias $aPassword $sWork }
            $sJava = if (Test-Path -LiteralPath $oConfig.Java) {
                $sPreference = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
                try { (@(& $oConfig.Java -version 2>&1 | ForEach-Object { "$_" }) | Select-Object -First 1) } finally { $ErrorActionPreference = $sPreference }
            }
            $sFolder = Split-Path -Parent $oConfig.KeystorePath
            $sName = Split-Path -Leaf $oConfig.KeystorePath
            $aBackups = @(Get-ChildItem -LiteralPath $sFolder -Filter "$sName.*.bak" -File -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending | ForEach-Object { [pscustomobject]@{ Name = $_.Name; Path = $_.FullName; LastWriteTime = $_.LastWriteTime } })
            [pscustomobject]@{
                InstallFolder = $oConfig.InstallFolder; ServerXml = $oConfig.ServerXml; Port = $oConfig.Port; ConnectorId = $oConfig.ConnectorId
                KeystorePath = $oConfig.KeystorePath; KeystoreType = $oConfig.KeystoreType; KeyAlias = $sAlias; AliasConfigured = [bool]$oConfig.KeyAlias
                KeyType = $oConfig.KeyType; Entries = $aEntries; CertificateRawData = $aRaw; Backups = $aBackups; JavaVersion = $sJava
                ServiceName = $oConfig.ServiceName; ServiceDisplayName = $oConfig.ServiceDisplayName; ServiceState = $oConfig.ServiceState
            }
        } finally {
            Remove-Item Env:\EPO_KS_PASS -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $sWork -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    $oCertificate = if ($oResult.CertificateRawData) {
        New-Object System.Security.Cryptography.X509Certificates.X509Certificate2(, [byte[]]@($oResult.CertificateRawData))
    }
    return [pscustomobject]@{
        InstallFolder      = $oResult.InstallFolder
        ServerXml          = $oResult.ServerXml
        Port               = $oResult.Port
        ConnectorId        = $oResult.ConnectorId
        KeystorePath       = $oResult.KeystorePath
        KeystoreType       = $oResult.KeystoreType
        KeyAlias           = $oResult.KeyAlias
        AliasConfigured    = $oResult.AliasConfigured
        KeyType            = $oResult.KeyType
        Entries            = @($oResult.Entries | ForEach-Object { [pscustomobject]@{ Alias = $_.Alias; Type = $_.Type } })
        Certificate        = $oCertificate
        Backups            = @($oResult.Backups | ForEach-Object { [pscustomobject]@{ Name = $_.Name; Path = $_.Path; LastWriteTime = $_.LastWriteTime } })
        JavaVersion        = $oResult.JavaVersion
        ServiceName        = $oResult.ServiceName
        ServiceDisplayName = $oResult.ServiceDisplayName
        ServiceState       = $oResult.ServiceState
    }
}
