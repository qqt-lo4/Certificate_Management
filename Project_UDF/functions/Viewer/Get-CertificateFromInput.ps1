function Get-CertificateFromInput {
    # Loads the certificates designated by:
    #   - a file path
    #   - an HTTPS URL or rdp://server[:port] (3389 by default)
    #   - "server\instance[,port]" or "server,port": SQL Server syntaxes (without port, the port of
    #     the instance is asked to the SQL Server Browser)
    #   - "host[:port]" (port 443 by default): direct TLS, SQL Server and RDP at the same time, first answer wins
    # For a server, the certificate it presents to its clients is returned.
    Param(
        [Parameter(Mandatory)]
        [string]$InputString,
        [ref]$ConnectionInfo
    )
    $sInput = $InputString.Trim().Trim('"').Trim("'")
    if ($sInput -match '^https://.+') {
        if ($ConnectionInfo) {
            $oHttpsUri = [Uri]$sInput
            $ConnectionInfo.Value = [pscustomobject]@{
                Transport = "TLS direct"
                HostName = $oHttpsUri.Host
                Port = $oHttpsUri.Port
                InstanceName = $null
            }
        }
        Write-Host "Fetching certificate from $sInput ..." -ForegroundColor Cyan
        return Get-CertificateFromUrl -Url $sInput
    }
    if ($sInput -match '^rdp://') {
        $oRdpUri = [Uri]$sInput
        if (-not $oRdpUri.Host -or $oRdpUri.Port -eq 0 -or $oRdpUri.UserInfo -or $oRdpUri.Query -or $oRdpUri.Fragment -or $oRdpUri.AbsolutePath -notin @('', '/')) {
            throw "Invalid RDP URL: $sInput"
        }
        $iRdpPort = if ($oRdpUri.Port -gt 0) { $oRdpUri.Port } else { 3389 }
        if ($ConnectionInfo) {
            $ConnectionInfo.Value = [pscustomobject]@{
                Transport = "RDP"
                HostName = $oRdpUri.Host
                Port = $iRdpPort
                InstanceName = $null
            }
        }
        Write-Host "Fetching RDP certificate from $($oRdpUri.Host):$iRdpPort ..." -ForegroundColor Cyan
        return Get-CertificateFromRDP -ComputerName $oRdpUri.Host -Port $iRdpPort
    }
    if (Test-Path -LiteralPath $sInput -PathType Leaf) {
        return Read-CertificateFile -Path $sInput
    }
    if ($sInput -match '^(?<server>[^\\,:\s]+)(?:\\(?<instance>[^\\,:\s]+)(?:,(?<port>[0-9]{1,5}))?|,(?<port>[0-9]{1,5}))$') {
        $hSql = @{ ComputerName = $Matches.server }
        if ($Matches.instance) { $hSql.InstanceName = $Matches.instance }
        if ($Matches.port) { $hSql.Port = [int]$Matches.port }
        if ($ConnectionInfo) {
            $ConnectionInfo.Value = [pscustomobject]@{
                Transport = "SQL Server"
                HostName = $Matches.server
                Port = if ($Matches.port) { [int]$Matches.port } else { $null }
                InstanceName = $Matches.instance
            }
        }
        Write-Host "Fetching certificate from SQL Server $sInput ..." -ForegroundColor Cyan
        return Get-CertificateFromSqlServer @hSql
    }
    $oHostPort = [regex]::Match($sInput, (Get-HostPortRegex -FullLine))
    if ($oHostPort.Success) {
        $sHost = $oHostPort.Groups["Host"].Value
        $iPort = if ($oHostPort.Groups["Port"].Success) { [int]$oHostPort.Groups["Port"].Value } else { 443 }
        Write-Host "Fetching certificate from ${sHost}:$iPort (direct TLS, SQL Server and RDP at the same time) ..." -ForegroundColor Cyan
        return Get-CertificateFromHostRace -HostName $sHost -Port $iPort -ConnectionInfo $ConnectionInfo
    }
    throw "'$sInput' is neither an existing file, an HTTPS or RDP URL, a host[:port] nor a SQL Server instance (server\instance)"
}
