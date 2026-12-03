@{
    # Module manifest for PSSomeVMwareThings

    # Script module associated with this manifest
    RootModule        = 'PSSomeVMwareThings.psm1'

    # Version number of this module
    ModuleVersion     = '1.0.0'

    # ID used to uniquely identify this module
    GUID              = '1cdb5adc-8a53-4daa-9311-55b4587f7980'

    # Author of this module
    Author            = 'Loïc Ade'

    # Description of the functionality provided by this module
    Description       = 'VMware vCenter vSphere REST API wrapper: session handling, datacenter / host / VM inventory, networks (port groups) and tagging.'

    # Minimum version of PowerShell required by this module
    PowerShellVersion = '5.1'

    # Functions to export from this module
    FunctionsToExport = '*'

    # Cmdlets to export from this module
    CmdletsToExport   = @()

    # Variables to export from this module
    VariablesToExport = @()

    # Aliases to export from this module
    AliasesToExport   = @()

    # Private data to pass to the module specified in RootModule
    PrivateData       = @{
        PSData = @{
            Tags       = @('VMware', 'vCenter', 'vSphere', 'Virtualization', 'API')
            ProjectUri = ''
        }
    }
}
