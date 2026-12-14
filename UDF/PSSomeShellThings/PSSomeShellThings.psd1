@{
    # Module manifest for PSSomeShellThings

    # Script module associated with this manifest
    RootModule        = 'PSSomeShellThings.psm1'

    # Version number of this module
    ModuleVersion     = '1.1.0'

    # ID used to uniquely identify this module
    GUID              = '07f08505-1a0c-4da7-b1c8-686eff12bafc'

    # Author of this module
    Author            = 'Loïc Ade'

    # Description of the functionality provided by this module
    Description       = 'Interactive text shells over any transport (SSH, Telnet...): expect-like waits, commands with prompt detection, automatic pager answers, cleaning of terminal escape sequences.'

    # Minimum version of PowerShell required by this module
    PowerShellVersion = '5.1'

    # Modules that must be imported before this module
    RequiredModules   = @()

    # Functions to export from this module
    FunctionsToExport = '*'

    # Cmdlets to export from this module
    CmdletsToExport   = @()

    # Variables to export from this module
    VariablesToExport  = @()

    # Aliases to export from this module
    AliasesToExport    = @()

    # Private data to pass to the module specified in RootModule
    PrivateData       = @{
        PSData = @{
            Tags       = @('Shell', 'Terminal', 'Expect', 'Network', 'SSH', 'Telnet')
            ProjectUri = ''
        }
    }
}
