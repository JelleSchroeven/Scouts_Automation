function New-ScoutItem {
    <#
    .SYNOPSIS
        Voegt een materiaalartikel toe aan de catalogus.
    .DESCRIPTION
        Registreert een nieuw artikel met zijn gewicht per stuk. Het gewicht wordt later
        gebruikt om het totaalgewicht van de lading te berekenen.

        De functie aanvaardt objecten via de pipeline, zodat een volledige catalogus in
        één keer uit een CSV-bestand ingelezen kan worden. Nederlandstalige kolomnamen
        (Artikel, Categorie, GewichtKg, Eenheid) worden herkend.

        Alle artikelen uit één pipeline worden in één schrijfactie opgeslagen.
        Bestaat een artikel al, dan volgt een fout voor dat artikel en worden de andere
        artikelen gewoon toegevoegd.
    .PARAMETER Name
        Unieke naam van het artikel, bijvoorbeeld 'Schild' of 'Tent 6p'.
    .PARAMETER Category
        Categorie om artikelen te groeperen, bijvoorbeeld 'Keuken' of 'Spel'. Standaard 'Algemeen'.
    .PARAMETER WeightKg
        Gewicht van één stuk in kilogram (decimaal met een punt, bijvoorbeeld 2.5).
    .PARAMETER Unit
        Eenheid waarin het artikel geteld wordt. Standaard 'stuk'.
    .EXAMPLE
        New-ScoutItem -Name 'Schild' -Category 'Spel' -WeightKg 1.2

        Voegt één artikel toe.
    .EXAMPLE
        Import-Csv .\examples\catalogus.csv -Delimiter ';' | New-ScoutItem

        Leest een volledige catalogus in uit een CSV-bestand (zoals Excel het in België opslaat).
    .EXAMPLE
        New-ScoutItem -Name 'Tent 6p' -WeightKg 18 -WhatIf

        Toont wat er zou gebeuren, zonder iets op te slaan.
    .INPUTS
        Objecten met de eigenschappen Name, Category, WeightKg en Unit (of de Nederlandse aliassen).
    .OUTPUTS
        ScoutAutomation.Item, het toegevoegde artikel.
    .LINK
        Get-ScoutItem
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType('ScoutAutomation.Item')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [Alias('Artikel', 'Naam')]
        [ValidateNotNullOrEmpty()]
        [ValidateLength(1, 64)]
        [string]
        $Name,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('Categorie')]
        [ValidateLength(0, 64)]
        [string]
        $Category = 'Algemeen',

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('GewichtKg', 'Gewicht')]
        [ValidateRange(0, 10000)]
        [double]
        $WeightKg,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('Eenheid')]
        [ValidateLength(0, 32)]
        [string]
        $Unit = 'stuk'
    )

    begin {
        try {
            $data = Read-ScoutData -Entity Item
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        $added = [System.Collections.Generic.List[object]]::new()
    }

    process {
        $Name = $Name.Trim()

        if ((Get-ScoutRecordIndex -List $data.Items -KeyProperty 'Name' -Key $Name) -ge 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ItemAlreadyExists' -Category ResourceExists -TargetObject $Name `
                        -Message "Het artikel '$Name' bestaat al. Gebruik Set-ScoutItem om het te wijzigen."))
            return
        }

        # Lege CSV-cellen krijgen de standaardwaarde.
        if ([string]::IsNullOrWhiteSpace($Category)) { $Category = 'Algemeen' }
        if ([string]::IsNullOrWhiteSpace($Unit)) { $Unit = 'stuk' }

        $item = ConvertTo-ScoutObject -Entity Item -InputObject ([pscustomobject]@{
                Name     = $Name
                Category = $Category.Trim()
                WeightKg = $WeightKg
                Unit     = $Unit.Trim()
            })

        if ($PSCmdlet.ShouldProcess($Name, "Artikel toevoegen aan de catalogus ($WeightKg kg per $Unit)")) {
            $data.Items.Add($item)
            $added.Add($item)
        }
    }

    end {
        if ($added.Count -eq 0) {
            return
        }
        try {
            $null = Save-ScoutData -Entity Item -Items $data.Items -ExpectedVersion $data.Version
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        # Pas teruggeven na een geslaagde opslag, zodat de uitvoer altijd overeenkomt met wat er bewaard is.
        $added
    }
}
