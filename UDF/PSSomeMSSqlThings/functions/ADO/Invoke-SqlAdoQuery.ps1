function Invoke-SqlAdoQuery {
    [CmdletBinding()]
    param (
        [AllowNull()]
        [System.Data.SqlClient.SqlConnection] $Connection,

        [Parameter(Mandatory)]
        [string] $Query,

        [ValidateRange(0, 3600)]
        [int] $CommandTimeout = 30
    )

    $oConnection = if ($null -eq $Connection) {
        if ($null -eq $global:SqlAdoConnection) {
            throw 'No SQL connection was provided and no global connection exists.'
        } else  {
            $global:SqlAdoConnection
        }
    } else {
        $Connection
    }
    

    if ($oConnection.State -ne [System.Data.ConnectionState]::Open) {
        throw 'The SQL connection is not open.'
    }

    $command = $oConnection.CreateCommand()
    $command.CommandText = $Query
    $command.CommandTimeout = $CommandTimeout
    $reader = $null

    try {
        $reader = $command.ExecuteReader()

        while ($reader.Read()) {
            # Convert each row into a PowerShell object.
            $row = [ordered]@{}

            for ($i = 0; $i -lt $reader.FieldCount; $i++) {
                $columnName = $reader.GetName($i)

                if ($reader.IsDBNull($i)) {
                    $row[$columnName] = $null
                }
                else {
                    $row[$columnName] = $reader.GetValue($i)
                }
            }

            [pscustomobject] $row
        }
    }
    finally {
        if ($null -ne $reader) {
            $reader.Dispose()
        }

        $command.Dispose()
    }
}
