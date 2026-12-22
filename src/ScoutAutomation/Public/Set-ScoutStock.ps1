function Set-ScoutStock {
    <#
    .SYNOPSIS
        Sets or adjusts the stock of an item.
    .DESCRIPTION
        Two ways to change the stock:
          -Quantity   : set the counted quantity (for example after a stocktake).
          -Adjustment : add or subtract a number (for example +4 after a purchase,
                        -1 if something is broken).
        The item must exist in the catalogue. The stock can never become negative.
        All changes from one pipeline are saved in one write action.
    .PARAMETER ItemName
        Name of the item in the catalogue.
    .PARAMETER Quantity
        New quantity in stock (0 or more).
    .PARAMETER Adjustment
        Number that is added to the current stock (negative to subtract).
    .PARAMETER PassThru
        Returns the changed stock record.
    .EXAMPLE
        Set-ScoutStock -ItemName 'Schild' -Quantity 8

        After a stocktake: there are 8 shields.
    .EXAMPLE
        Set-ScoutStock -ItemName 'Tent 6p' -Adjustment -1 -PassThru

        One tent is broken. Shows the new stock.
    .EXAMPLE
        Import-Csv .\examples\voorraad.csv -Delimiter ';' | Set-ScoutStock -WhatIf

        Shows which stock a stocktake list would set, without saving anything.
    .INPUTS
        Objects with the properties ItemName (or Artikel/Name) and Quantity (or Aantal).
    .OUTPUTS
        ScoutAutomation.Stock, only with -PassThru.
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
        # The item must exist. We use the spelling from the catalogue.
        $itemIndex = Get-ScoutRecordIndex -List $catalog -KeyProperty 'Name' -Key $ItemName
        if ($itemIndex -lt 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ItemNotFound' -Category ObjectNotFound -TargetObject $ItemName `
                        -Message "The item '$ItemName' does not exist in the catalogue. Add it first with New-ScoutItem."))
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
                        -Message "The stock of '$canonicalName' cannot become negative (current $current, adjustment $Adjustment)."))
            return
        }

        if ($PSCmdlet.ShouldProcess($canonicalName, "Change stock from $current to $newQuantity")) {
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
