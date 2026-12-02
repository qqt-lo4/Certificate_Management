function Get-CertificateFromHostRace {
    # Reads the certificate of host:port over direct TLS, SQL Server (TDS) and RDP concurrently;
    # the first attempt that returns a certificate wins.
    # The losing attempt is asked to stop and ends in the background (bounded by its own timeout).
    Param(
        [Parameter(Mandatory)]
        [string]$HostName,
        [Parameter(Mandatory)]
        [int]$Port,
        [ref]$ConnectionInfo
    )
    # Each attempt runs in its own runspace, with the network functions it needs
    $oIss = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    foreach ($sFunction in "Get-CertificateFromUrl", "Get-CertificateFromSqlServer", "Get-CertificateFromRDP") {
        $oIss.Commands.Add((New-Object System.Management.Automation.Runspaces.SessionStateFunctionEntry($sFunction, (Get-Command $sFunction).Definition)))
    }
    $sHostOnly = $HostName.Trim("[", "]")
    $aAttempts = @(
        [pscustomobject]@{ Name = "TLS direct"; Script = 'param($h, $p) Get-CertificateFromUrl -Url "https://${h}:$p"'; Host = $HostName; PS = $null; Handle = $null; Error = $null }
        [pscustomobject]@{ Name = "SQL Server"; Script = 'param($h, $p) Get-CertificateFromSqlServer -ComputerName $h -Port $p -TdsOnly'; Host = $sHostOnly; PS = $null; Handle = $null; Error = $null }
        [pscustomobject]@{ Name = "RDP"; Script = 'param($h, $p) Get-CertificateFromRDP -ComputerName $h -Port $p'; Host = $sHostOnly; PS = $null; Handle = $null; Error = $null }
    )
    foreach ($oAttempt in $aAttempts) {
        $oAttempt.PS = [PowerShell]::Create($oIss).AddScript($oAttempt.Script).AddArgument($oAttempt.Host).AddArgument($Port)
        $oAttempt.Handle = $oAttempt.PS.BeginInvoke()
    }
    $oWinner = $null
    $oCertificate = $null
    try {
        $aPending = [System.Collections.ArrayList]@($aAttempts)
        while ($aPending.Count -gt 0 -and -not $oCertificate) {
            $iDone = [System.Threading.WaitHandle]::WaitAny([System.Threading.WaitHandle[]]@($aPending | ForEach-Object { $_.Handle.AsyncWaitHandle }))
            $oAttempt = $aPending[$iDone]
            $aPending.RemoveAt($iDone)
            try {
                $oResult = @($oAttempt.PS.EndInvoke($oAttempt.Handle) | Where-Object { $_ -is [System.Security.Cryptography.X509Certificates.X509Certificate2] })
                if ($oResult.Count -gt 0) {
                    $oCertificate = $oResult[0]
                    $oWinner = $oAttempt
                } else {
                    $oAttempt.Error = if ($oAttempt.PS.Streams.Error.Count -gt 0) { "$($oAttempt.PS.Streams.Error[0])" } else { "no certificate" }
                }
            } catch {
                $oInner = $_.Exception
                while ($oInner.InnerException) { $oInner = $oInner.InnerException }
                $oAttempt.Error = $oInner.Message
            }
        }
    } finally {
        foreach ($oAttempt in $aAttempts) {
            if ($oAttempt.Handle.IsCompleted) {
                $oAttempt.PS.Dispose()
            } else {
                $null = $oAttempt.PS.BeginStop($null, $null)
            }
        }
    }
    if (-not $oCertificate) {
        throw ("No certificate from ${HostName}:$Port. " + (($aAttempts | ForEach-Object { "$($_.Name): $($_.Error)" }) -join " / "))
    }
    if ($ConnectionInfo) {
        $ConnectionInfo.Value = [pscustomobject]@{
            Transport = $oWinner.Name
            HostName = $sHostOnly
            Port = $Port
            InstanceName = $null
        }
    }
    Write-Host "Certificate retrieved via $($oWinner.Name)." -ForegroundColor Cyan
    return $oCertificate
}
