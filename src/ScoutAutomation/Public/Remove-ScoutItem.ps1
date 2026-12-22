function Remove-ScoutItem {
    <#
    .SYNOPSIS
        Removes a material item from the catalogue.
    .DESCRIPTION
        Removes the item from the catalogue. If stock of the item is still registered, the item
        is NOT removed, unless -Force is given. With -Force the stock record of the item is
        removed too, so no stock is left for an item that
        no longer exists.
    .PARAMETER Name
        Name of the item.
    .PARAMETER Force
        Removes the item even if there is still stock of it, together with that stock.
    .EXAMPLE
        Remove-ScoutItem -Name 'Kapotte tent'

        Removes an item without stock (does not ask for confirmation).
    .EXAMPLE
        Get-ScoutItem -Category 'Oud*' | Remove-ScoutItem -Force -WhatIf

        Shows which items and stock would be removed.
    .INPUTS
        Objects with a property Name, for example from Get-ScoutItem.
    .OUTPUTS
        None.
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
                        -Message "The item '$Name' does not exist in the catalogue."))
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
                        -Message "The item '$itemName' still has $quantity piece(s) in stock. Use -Force to remove the item together with its stock."))
            return
        }

        $action = 'Remove item from the catalogue'
        if ($quantity -gt 0) {
            $action += " (together with $quantity piece(s) of stock)"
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
            # First the stock, then the catalogue: if the second step fails, at most an item
            # without stock is left, never stock without an item.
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
