function Set-ScoutStock {
    <#
    .SYNOPSIS
        Stelt de voorraad van een artikel in of past ze aan.
    .DESCRIPTION
        Twee manieren om de voorraad te wijzigen:
          -Quantity   : de getelde hoeveelheid instellen (bijvoorbeeld na een inventaris).
          -Adjustment : een aantal bijtellen of aftrekken (bijvoorbeeld +4 na een aankoop,
                        -1 als er iets kapot is).
        Het artikel moet in de catalogus bestaan. De voorraad kan nooit negatief worden.
        Alle wijzigingen uit één pipeline worden in één schrijfactie opgeslagen.
    .PARAMETER ItemName
        Naam van het artikel uit de catalogus.
    .PARAMETER Quantity
        Nieuwe hoeveelheid in voorraad (0 of meer).
    .PARAMETER Adjustment
        Aantal dat bij de huidige voorraad opgeteld wordt (negatief om af te trekken).
    .PARAMETER PassThru
        Geeft de gewijzigde voorraadregel terug.
    .EXAMPLE
        Set-ScoutStock -ItemName 'Schild' -Quantity 8

        Na een inventaris: er zijn 8 schilden.
    .EXAMPLE
        Set-ScoutStock -ItemName 'Tent 6p' -Adjustment -1 -PassThru

        Eén tent is kapot. Toont de nieuwe voorraad.
    .EXAMPLE
        Import-Csv .\examples\voorraad.csv -Delimiter ';' | Set-ScoutStock -WhatIf

        Toont welke voorraad een inventarislijst zou instellen, zonder iets op te slaan.
    .INPUTS
        Objecten met de eigenschappen ItemName (of Artikel/Name) en Quantity (of Aantal).
    .OUTPUTS
        ScoutAutomation.Stock, enkel met -PassThru.
    .LINK
        Get-ScoutStock
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium', DefaultParameterSetName = 'Absolute')]
    [OutputType('ScoutAutomation.Stock')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [Alias('Name', 'Artikel')]
        [ValidateNotNullOrEmpty()]
        [string]
        $ItemName,

        [Parameter(Mandatory, Position = 1, ParameterSetName = 'Absolute', ValueFromPipelineByPropertyName)]
        [Alias('Aantal')]
        [ValidateRange(0, 100000)]
        [int]
        $Quantity,

        [Parameter(Mandatory, ParameterSetName = 'Relative')]
        [ValidateRange(-100000, 100000)]
        [int]
        $Adjustment,

        [Parameter()]
        [switch]
        $PassThru
    )

    begin {
        try {
            $catalog = (Read-ScoutData -Entity Item).Items
            $data = Read-ScoutData -Entity Stock
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        $updated = [System.Collections.Generic.List[object]]::new()
    }

    process {
        # Het artikel moet bestaan. We nemen de schrijfwijze uit de catalogus over.
        $itemIndex = Get-ScoutRecordIndex -List $catalog -KeyProperty 'Name' -Key $ItemName
        if ($itemIndex -lt 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ItemNotFound' -Category ObjectNotFound -TargetObject $ItemName `
                        -Message "Het artikel '$ItemName' bestaat niet in de catalogus. Voeg het eerst toe met New-ScoutItem."))
            return
        }
        $canonicalName = $catalog[$itemIndex].Name

        $stockIndex = Get-ScoutRecordIndex -List $data.Items -KeyProperty 'ItemName' -Key $canonicalName
        $current = 0
        if ($stockIndex -ge 0) {
            $current = $data.Items[$stockIndex].Quantity
        }

        if ($PSCmdlet.ParameterSetName -eq 'Relative') {
            $newQuantity = $current + $Adjustment
        }
        else {
            $newQuantity = $Quantity
        }

        if ($newQuantity -lt 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'StockNegative' -Category InvalidArgument -TargetObject $canonicalName `
                        -Message "De voorraad van '$canonicalName' kan niet negatief worden (huidig $current, aanpassing $Adjustment)."))
            return
        }

        if ($PSCmdlet.ShouldProcess($canonicalName, "Voorraad wijzigen van $current naar $newQuantity")) {
            $record = ConvertTo-ScoutObject -Entity Stock -InputObject ([pscustomobject]@{
                    ItemName    = $canonicalName
                    Quantity    = $newQuantity
                    LastUpdated = (Get-Date)
                })
            if ($stockIndex -ge 0) {
                $data.Items[$stockIndex] = $record
            }
            else {
                $data.Items.Add($record)
            }
            $updated.Add($record)
        }
    }

    end {
        if ($updated.Count -eq 0) {
            return
        }
        try {
            $null = Save-ScoutData -Entity Stock -Items $data.Items -ExpectedVersion $data.Version
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        if ($PassThru) {
            $updated
        }
    }
}
