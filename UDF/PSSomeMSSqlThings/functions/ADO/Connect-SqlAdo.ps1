function Connect-SqlAdo {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string] $ServerInstance,

        [string] $Database = 'master',

        [ValidateRange(1, 300)]
        [int] $ConnectionTimeout = 15,

        [switch] $TrustServerCertificate,

        [switch] $GlobalVar
    )

    # Do not overwrite an existing global connection.
    if (
        $GlobalVar -and
        $null -ne $global:SqlAdoConnection
    ) {
        throw 'A global SQL connection already exists. Disconnect it first.'
    }

    # Build the connection string using Windows authentication.
    $builder = [System.Data.SqlClient.SqlConnectionStringBuilder]::new()

    $builder['Data Source'] = $ServerInstance
    $builder['Initial Catalog'] = $Database
    $builder['Integrated Security'] = $true
    $builder['Encrypt'] = $true
    $builder['TrustServerCertificate'] = [bool] $TrustServerCertificate
    $builder['Connect Timeout'] = $ConnectionTimeout
    $builder['Application Name'] = 'PowerShell ADO.NET'

    $connection = [System.Data.SqlClient.SqlConnection]::new(
        $builder.ConnectionString
    )

    try {
        $connection.Open()

        if ($GlobalVar) {
            $global:SqlAdoConnection = $connection
        }
        else {
            return $connection
        }
    }
    catch {
        $connection.Dispose()
        throw
    }
}
