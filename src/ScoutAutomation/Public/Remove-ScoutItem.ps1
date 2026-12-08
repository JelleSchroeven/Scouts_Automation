function Remove-ScoutItem {
    <#
    .SYNOPSIS
        Verwijdert een materiaalartikel uit de catalogus.
    .DESCRIPTION
        Verwijdert het artikel uit de catalogus. Als er nog voorraad van het artikel
        geregistreerd is, wordt het artikel NIET verwijderd, tenzij -Force opgegeven
        wordt. Met -Force wordt ook de voorraadregel van het artikel verwijderd, zodat
        er geen voorraad overblijft voor een artikel dat niet meer bestaat.
    .PARAMETER Name
        Naam van het artikel.
    .PARAMETER Force
        Verwijdert het artikel ook als er nog voorraad van is, samen met die voorraad.
    .EXAMPLE
        Remove-ScoutItem -Name 'Kapotte tent'

        Verwijdert een artikel zonder voorraad (vraagt geen bevestiging).
    .EXAMPLE
        Get-ScoutItem -Category 'Oud*' | Remove-ScoutItem -Force -WhatIf

        Toont welke artikelen en voorraad verwijderd zouden worden.
    .INPUTS
        Objecten met een eigenschap Name, bijvoorbeeld uit Get-ScoutItem.
    .OUTPUTS
        Geen.
    .LINK
        Get-ScoutItem
    .LINK
        Set-ScoutStock
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType([void])]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Artikel', 'ItemName')]
        [ValidateNotNullOrEmpty()]
        [string]
        $Name,

        [Parameter()]
        [switch]
        $Force
    )

    begin {
        try {
            $itemData = Read-ScoutData -Entity Item
            $stockData = Read-ScoutData -Entity Stock
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        $itemsChanged = $false
        $stockChanged = $false
    }

    process {
        $itemIndex = Get-ScoutRecordIndex -List $itemData.Items -KeyProperty 'Name' -Key $Name
        if ($itemIndex -lt 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ItemNotFound' -Category ObjectNotFound -TargetObject $Name `
                        -Message "Het artikel '$Name' bestaat niet in de catalogus."))
            return
        }

        $itemName = $itemData.Items[$itemIndex].Name
        $stockIndex = Get-ScoutRecordIndex -List $stockData.Items -KeyProperty 'ItemName' -Key $itemName
        $quantity = 0
        if ($stockIndex -ge 0) {
            $quantity = $stockData.Items[$stockIndex].Quantity
        }

        if ($quantity -gt 0 -and -not $Force) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ItemHasStock' -Category ResourceExists -TargetObject $itemName `
                        -Message "Het artikel '$itemName' heeft nog $quantity stuk(s) in voorraad. Gebruik -Force om artikel en voorraad samen te verwijderen."))
            return
        }

        $action = 'Artikel verwijderen uit de catalogus'
        if ($quantity -gt 0) {
            $action += " (samen met $quantity stuk(s) voorraad)"
        }

        if ($PSCmdlet.ShouldProcess($itemName, $action)) {
            $itemData.Items.RemoveAt($itemIndex)
            $itemsChanged = $true
            if ($stockIndex -ge 0) {
                $stockData.Items.RemoveAt($stockIndex)
                $stockChanged = $true
            }
        }
    }

    end {
        try {
            # Eerst de voorraad, dan de catalogus: als de tweede stap faalt, blijft er
            # hoogstens een artikel zonder voorraad over, nooit voorraad zonder artikel.
            if ($stockChanged) {
                $null = Save-ScoutData -Entity Stock -Items $stockData.Items -ExpectedVersion $stockData.Version
            }
            if ($itemsChanged) {
                $null = Save-ScoutData -Entity Item -Items $itemData.Items -ExpectedVersion $itemData.Version
            }
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
    }
}
