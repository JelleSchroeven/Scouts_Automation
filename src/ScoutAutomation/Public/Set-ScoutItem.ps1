function Set-ScoutItem {
    <#
    .SYNOPSIS
        Wijzigt een bestaand materiaalartikel in de catalogus.
    .DESCRIPTION
        Past de categorie, het gewicht of de eenheid van een artikel aan. Enkel de
        opgegeven parameters worden gewijzigd, de rest blijft behouden.
        De naam is de sleutel en kan niet gewijzigd worden (verwijder het artikel en
        maak een nieuw aan, zodat de voorraad niet ongemerkt aan een andere naam hangt).
    .PARAMETER Name
        Naam van het artikel dat gewijzigd wordt.
    .PARAMETER Category
        Nieuwe categorie.
    .PARAMETER WeightKg
        Nieuw gewicht per stuk in kilogram.
    .PARAMETER Unit
        Nieuwe eenheid.
    .PARAMETER PassThru
        Geeft het gewijzigde artikel terug.
    .EXAMPLE
        Set-ScoutItem -Name 'Tent 6p' -WeightKg 21.5

        Past het gewicht van een tent aan.
    .EXAMPLE
        Get-ScoutItem -Category 'Spel' | Set-ScoutItem -Category 'Spelmateriaal' -WhatIf

        Toont welke artikelen een nieuwe categorie zouden krijgen.
    .INPUTS
        Objecten met een eigenschap Name, bijvoorbeeld uit Get-ScoutItem.
    .OUTPUTS
        ScoutAutomation.Item, enkel met -PassThru.
    .LINK
        Get-ScoutItem
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType('ScoutAutomation.Item')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Artikel', 'ItemName')]
        [ValidateNotNullOrEmpty()]
        [string]
        $Name,

        [Parameter()]
        [Alias('Categorie')]
        [ValidateNotNullOrEmpty()]
        [ValidateLength(1, 64)]
        [string]
        $Category,

        [Parameter()]
        [Alias('GewichtKg', 'Gewicht')]
        [ValidateRange(0, 10000)]
        [double]
        $WeightKg,

        [Parameter()]
        [Alias('Eenheid')]
        [ValidateNotNullOrEmpty()]
        [ValidateLength(1, 32)]
        [string]
        $Unit,

        [Parameter()]
        [switch]
        $PassThru
    )

    begin {
        try {
            $data = Read-ScoutData -Entity Item
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        $updated = [System.Collections.Generic.List[object]]::new()
    }

    process {
        $index = Get-ScoutRecordIndex -List $data.Items -KeyProperty 'Name' -Key $Name
        if ($index -lt 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ItemNotFound' -Category ObjectNotFound -TargetObject $Name `
                        -Message "Het artikel '$Name' bestaat niet in de catalogus."))
            return
        }

        $item = $data.Items[$index]
        $changes = [System.Collections.Generic.List[string]]::new()
        if ($PSBoundParameters.ContainsKey('Category')) { $changes.Add("categorie '$Category'") }
        if ($PSBoundParameters.ContainsKey('WeightKg')) { $changes.Add("gewicht $WeightKg kg") }
        if ($PSBoundParameters.ContainsKey('Unit')) { $changes.Add("eenheid '$Unit'") }

        if ($changes.Count -eq 0) {
            Write-Warning "Geen wijzigingen opgegeven voor '$($item.Name)'. Gebruik -Category, -WeightKg of -Unit."
            return
        }

        if ($PSCmdlet.ShouldProcess($item.Name, "Artikel wijzigen: $($changes -join ', ')")) {
            if ($PSBoundParameters.ContainsKey('Category')) { $item.Category = $Category.Trim() }
            if ($PSBoundParameters.ContainsKey('WeightKg')) { $item.WeightKg = $WeightKg }
            if ($PSBoundParameters.ContainsKey('Unit')) { $item.Unit = $Unit.Trim() }
            $updated.Add($item)
        }
    }

    end {
        if ($updated.Count -eq 0) {
            return
        }
        try {
            $null = Save-ScoutData -Entity Item -Items $data.Items -ExpectedVersion $data.Version
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        if ($PassThru) {
            $updated
        }
    }
}
