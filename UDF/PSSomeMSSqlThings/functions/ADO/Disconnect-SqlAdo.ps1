function Disconnect-SqlAdo {
    [CmdletBinding()]
    param (
        [Parameter(ValueFromPipeline)]
        [System.Data.SqlClient.SqlConnection] $Connection
    )

    process {
        # Use the global connection when no connection was provided.
        if (-not $PSBoundParameters.ContainsKey('Connection')) {
            $Connection = $global:SqlAdoConnection
        }

        if ($null -eq $Connection) {
            throw 'No SQL connection was provided and no global connection exists.'
        }

        $Connection.Dispose()

        # Clear the global variable if it refers to this connection.
        if ([object]::ReferenceEquals($Connection, $global:SqlAdoConnection)) {
            $global:SqlAdoConnection = $null
        }
    }
}