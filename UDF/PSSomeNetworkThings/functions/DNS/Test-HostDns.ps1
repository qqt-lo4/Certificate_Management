function Test-HostDns {
    [CmdletBinding()]
    param (
        [Parameter(
            Mandatory,
            ValueFromPipeline,
            ValueFromPipelineByPropertyName
        )]
        [Alias('HostName')]
        [string[]] $Name
    )

    begin {
        # Resolve each name only once per invocation.
        $dnsCache = @{}
    }

    process {
        foreach ($item in $Name) {
            $hostName = $item.Trim()

            if ([string]::IsNullOrWhiteSpace($hostName)) {
                [pscustomobject]@{
                    Name      = $item
                    Resolved  = $false
                    IPAddress = @()
                    Error     = 'The hostname is empty.'
                }

                continue
            }

            if (-not $dnsCache.ContainsKey($hostName)) {
                try {
                    # -DnsOnly disables the DNS suffix search list, so short names
                    # must be qualified explicitly to avoid a false "server failure".
                    $candidates = @($hostName)

                    if ($hostName -notlike '*.*') {
                        $suffixes = @(
                            (Get-DnsClientGlobalSetting).SuffixSearchList
                            (Get-DnsClient |
                                Where-Object { $_.ConnectionSpecificSuffix } |
                                Select-Object -ExpandProperty ConnectionSpecificSuffix)
                        ) | Where-Object { $_ } | Select-Object -Unique

                        $candidates += $suffixes | ForEach-Object { "$hostName.$_" }
                    }

                    $records = @()
                    $lastError = $null

                    foreach ($candidate in $candidates) {
                        try {
                            $records = @(
                                Resolve-DnsName `
                                    -Name $candidate `
                                    -Type A_AAAA `
                                    -DnsOnly `
                                    -NoHostsFile `
                                    -ErrorAction Stop |
                                Where-Object { $_.Type -in 'A', 'AAAA' }
                            )

                            if ($records.Count -gt 0) { break }
                        }
                        catch {
                            $lastError = $_
                        }
                    }

                    if ($records.Count -eq 0 -and $null -ne $lastError) {
                        throw $lastError
                    }

                    $addresses = @(
                        $records |
                        Select-Object -ExpandProperty IPAddress -Unique
                    )

                    $dnsCache[$hostName] = [pscustomobject]@{
                        Resolved  = $addresses.Count -gt 0
                        IPAddress = $addresses
                        Error     = $null
                    }
                }
                catch {
                    $dnsCache[$hostName] = [pscustomobject]@{
                        Resolved  = $false
                        IPAddress = @()
                        Error     = $_.Exception.Message
                    }
                }
            }

            $result = $dnsCache[$hostName]

            [pscustomobject]@{
                Name      = $item
                Resolved  = $result.Resolved
                IPAddress = $result.IPAddress
                Error     = $result.Error
            }
        }
    }
}