function Get-SqlInstanceHostName {
    [CmdletBinding()]
    param (
        [Parameter(
            Mandatory,
            ValueFromPipeline,
            ValueFromPipelineByPropertyName
        )]
        [Alias('RegisteredName', 'SqlInstance')]
        [string[]] $Name
    )

    process {
        foreach ($item in $Name) {
            # Extract the hostname from SERVER, SERVER\INSTANCE, SERVER,PORT or SERVER\INSTANCE,PORT.
            (($item -split '\\', 2)[0] -split ',', 2)[0].Trim()
        }
    }
}