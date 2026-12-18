function Get-SqlCmsServer {
    [CmdletBinding()]
    param (
        [AllowNull()]
        [System.Data.SqlClient.SqlConnection] $Connection,

        [ValidateRange(0, 3600)]
        [int] $CommandTimeout = 30,

        [ValidateSet(
            'DnsHostName',
            'DnsResolved',
            'DnsIPAddress',
            'DnsError',
            '*'
        )]
        [string[]] $Properties = @()
    )

    $query = @'
;WITH ServerGroups AS
(
    -- Root group for SQL Server Database Engine instances.
    SELECT
        g.server_group_id,
        g.parent_id,
        g.name,
        CAST(N'' AS nvarchar(max)) AS GroupPath
    FROM msdb.dbo.sysmanagement_shared_server_groups AS g
    WHERE g.server_group_id = 1

    UNION ALL

    -- Build the full path for each group and subgroup.
    SELECT
        child.server_group_id,
        child.parent_id,
        child.name,
        CAST(
            CASE
                WHEN parent.GroupPath = N''
                    THEN child.name
                ELSE parent.GroupPath + N'\' + child.name
            END
            AS nvarchar(max)
        ) AS GroupPath
    FROM msdb.dbo.sysmanagement_shared_server_groups AS child
    INNER JOIN ServerGroups AS parent
        ON child.parent_id = parent.server_group_id
)
SELECT
    server.name        AS RegisteredName,
    server.server_name AS SqlInstance,
    serverGroup.name   AS GroupName,
    serverGroup.GroupPath,
    server.description AS Description
FROM msdb.dbo.sysmanagement_shared_registered_servers AS server
INNER JOIN ServerGroups AS serverGroup
    ON serverGroup.server_group_id = server.server_group_id
ORDER BY
    serverGroup.GroupPath,
    server.server_name
OPTION (MAXRECURSION 100);
'@

    $servers = @(
        Invoke-SqlAdoQuery `
            -Connection $Connection `
            -CommandTimeout $CommandTimeout `
            -Query $query
    )

    # Return the original objects when no additional properties are requested.
    if ($Properties.Count -eq 0) {
        $servers
        return
    }

    $availableProperties = @(
        'DnsHostName'
        'DnsResolved'
        'DnsIPAddress'
        'DnsError'
    )

    $selectedProperties = if ($Properties -contains '*') {
        $availableProperties
    }
    else {
        $Properties | Select-Object -Unique
    }

    # A hostname can be extracted without performing a DNS lookup.
    $requiresDns = @(
        $selectedProperties |
        Where-Object { $_ -in 'DnsResolved', 'DnsIPAddress', 'DnsError' }
    ).Count -gt 0

    # Cache results because several instances can share the same hostname.
    $dnsCache = @{}

    foreach ($server in $servers) {
        $hostName = Get-SqlInstanceHostName -Name $server.SqlInstance
        $dnsResult = $null

        if ($requiresDns -and -not [string]::IsNullOrWhiteSpace($hostName)) {
            if (-not $dnsCache.ContainsKey($hostName)) {
                $dnsCache[$hostName] = Test-HostDns -Name $hostName
            }

            $dnsResult = $dnsCache[$hostName]
        }

        # Preserve the original CMS properties.
        $outputObject = $server | Select-Object *

        foreach ($property in $selectedProperties) {
            switch ($property) {
                'DnsHostName' {
                    $value = $hostName
                }

                'DnsResolved' {
                    $value = $null -ne $dnsResult -and $dnsResult.Resolved
                }

                'DnsIPAddress' {
                    $value = @()

                    if ($null -ne $dnsResult) {
                        $value = @($dnsResult.IPAddress)
                    }
                }

                'DnsError' {
                    $value = if ($null -ne $dnsResult) {
                        $dnsResult.Error
                    }
                    else {
                        'The hostname is empty or was not checked.'
                    }
                }
            }

            $outputObject | Add-Member `
                -NotePropertyName $property `
                -NotePropertyValue $value
        }

        $outputObject
    }
}
