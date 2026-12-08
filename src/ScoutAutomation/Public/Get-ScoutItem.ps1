function Get-ScoutItem {
    <#
    .SYNOPSIS
        Haalt materiaalartikelen uit de catalogus op.
    .DESCRIPTION
        Geeft de artikelen uit de catalogus terug, met hun categorie, gewicht per stuk en
        eenheid. Zonder parameters worden alle artikelen getoond. Met -Name en -Category
        kan gefilterd worden, wildcards (* en ?) zijn toegelaten.
    .PARAMETER Name
        Naam van het artikel. Wildcards zijn toegelaten. Hoofdletterongevoelig.
    .PARAMETER Category
        Enkel artikelen uit deze categorie. Wildcards zijn toegelaten.
    .EXAMPLE
        Get-ScoutItem

        Toont de volledige catalogus.
    .EXAMPLE
        Get-ScoutItem -Name 'Tent*'

        Toont alle artikelen waarvan de naam met 'Tent' begint.
    .EXAMPLE
        Get-ScoutItem -Category Keuken | Measure-Object -Property WeightKg -Sum

        Berekent het totale gewicht van één stuk van elk keukenartikel.
    .INPUTS
        System.String. Namen kunnen via de pipeline doorgegeven worden.
    .OUTPUTS
        ScoutAutomation.Item
    .LINK
        New-ScoutItem
    .LINK
        Set-ScoutItem
    .LINK
        Remove-ScoutItem
    #>
    [CmdletBinding()]
    [OutputType('ScoutAutomation.Item')]
    param(
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Artikel', 'ItemName')]
        [SupportsWildcards()]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $Name,

        [Parameter()]
        [SupportsWildcards()]
        [ValidateNotNullOrEmpty()]
        [string]
        $Category
    )

    begin {
        try {
            $items = (Read-ScoutData -Entity Item).Items
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }

        if ($Category) {
            $items = @($items | Where-Object { $_.Category -like $Category })
        }
    }

    process {
        if (-not $Name) {
            $items
            return
        }

        foreach ($pattern in $Name) {
            $found = @($items | Where-Object { $_.Name -like $pattern })
            $found

            # Een exacte naam die niet bestaat is een fout, een zoekpatroon zonder resultaat niet.
            if ($found.Count -eq 0 -and -not [WildcardPattern]::ContainsWildcardCharacters($pattern)) {
                $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ItemNotFound' -Category ObjectNotFound -TargetObject $pattern `
                            -Message "Het artikel '$pattern' bestaat niet in de catalogus."))
            }
        }
    }
}
