function Get-ScoutConfiguration {
    <#
    .SYNOPSIS
        Toont de actieve configuratie van ScoutAutomation.
    .DESCRIPTION
        Geeft de configuratie terug die met Import-ScoutConfiguration (of automatisch bij
        het laden van de module) ingelezen werd, met alle paden als volledige paden.
    .EXAMPLE
        Get-ScoutConfiguration

        Toont de volledige configuratie.
    .EXAMPLE
        (Get-ScoutConfiguration).Paths.Data

        Toont enkel de map waarin de gegevens bewaard worden.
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
                    -Message 'Er is geen configuratie geladen. Voer eerst Import-ScoutConfiguration -Path <pad naar config.json> uit.'))
    }
    $script:ScoutConfig
}
