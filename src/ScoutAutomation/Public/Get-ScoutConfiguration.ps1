function Get-ScoutConfiguration {
    <#
    .SYNOPSIS
        Shows the active configuration of ScoutAutomation.
    .DESCRIPTION
        Returns the configuration that was loaded with Import-ScoutConfiguration (or
        automatically when the module was loaded), with all paths as full paths.
    .EXAMPLE
        Get-ScoutConfiguration

        Shows the full configuration.
    .EXAMPLE
        (Get-ScoutConfiguration).Paths.Data

        Shows only the folder in which the data is stored.
    .OUTPUTS
        ScoutAutomation.Configuration
    .LINK
        Import-ScoutConfiguration
    #>
    [CmdletBinding()]
    [OutputType('ScoutAutomation.Configuration')]
    param()

    if ($null -eq $script:ScoutConfig) {
        $PSCmdlet.ThrowTerminatingError((New-ScoutErrorRecord -ErrorId 'ConfigurationNotLoaded' -Category InvalidOperation `
                    -Message 'No configuration is loaded. Run Import-ScoutConfiguration -Path <path to config.json> first.'))
    }
    $script:ScoutConfig
}
