function Get-ScoutActivity {
    <#
    .SYNOPSIS
        Haalt activiteiten (kampen, weekends) op.
    .DESCRIPTION
        Geeft de geregistreerde activiteiten terug met hun periode, locatie en de takken
        die deelnemen. Met -Branch worden enkel activiteiten van die tak getoond, met
        -Upcoming enkel activiteiten die nog niet voorbij zijn.
    .PARAMETER Name
        Naam van de activiteit. Wildcards zijn toegelaten.
    .PARAMETER Branch
        Enkel activiteiten waaraan deze tak deelneemt.
    .PARAMETER Upcoming
        Enkel activiteiten waarvan de einddatum vandaag of later is.
    .EXAMPLE
        Get-ScoutActivity -Upcoming

        Toont alle activiteiten die nog moeten komen of bezig zijn.
    .EXAMPLE
        Get-ScoutActivity -Branch 'Wouters'

        Toont alle activiteiten van de Wouters.
    .INPUTS
        System.String
    .OUTPUTS
        ScoutAutomation.Activity
    .LINK
        New-ScoutActivity
    #>
    [CmdletBinding()]
    [OutputType('ScoutAutomation.Activity')]
    param(
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Activiteit')]
        [SupportsWildcards()]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $Name,

        [Parameter()]
        [Alias('Tak')]
        [ValidateNotNullOrEmpty()]
        [string]
        $Branch,

        [Parameter()]
        [switch]
        $Upcoming
    )

    begin {
        try {
            $activities = (Read-ScoutData -Entity Activity).Items
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }

        if ($Branch) {
            $activities = @($activities | Where-Object { $_.Branches -contains $Branch })
        }
        if ($Upcoming) {
            $today = (Get-Date).Date
            $activities = @($activities | Where-Object { $_.EndDate -ge $today })
        }
    }

    process {
        if (-not $Name) {
            $activities | Sort-Object -Property StartDate
            return
        }

        foreach ($pattern in $Name) {
            $found = @($activities | Where-Object { $_.Name -like $pattern } | Sort-Object -Property StartDate)
            $found

            if ($found.Count -eq 0 -and -not [WildcardPattern]::ContainsWildcardCharacters($pattern)) {
                $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ActivityNotFound' -Category ObjectNotFound -TargetObject $pattern `
                            -Message "De activiteit '$pattern' bestaat niet."))
            }
        }
    }
}
