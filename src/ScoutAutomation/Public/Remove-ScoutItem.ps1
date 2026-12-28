function Remove-ScoutItem {
    <#
    .SYNOPSIS
        Removes a material item from the catalogue.
    .DESCRIPTION
        Removes the item from the catalogue. If stock of the item is still registered, the item
        is NOT removed, unless -Force is given. With -Force the stock record of the item is
        removed too, so no stock is left for an item that
        no longer exists.

        Like Set-ScoutStock, it keeps the stock locked from reading to saving, so only one
        person at a time changes the stock. -WhatIf takes the lock too, so a dry run also
        gives DataFileLocked while someone else is changing the stock.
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
        $names = [System.Collections.Generic.List[string]]::new()
    }

    process {
        # Only collect here. Everything is checked and changed in end, with the stock locked
        # from reading to saving (see Set-ScoutStock): a lock taken here would stay open if
        # the pipeline breaks off before end.
        $names.Add($Name)
    }

    end {
        if ($names.Count -eq 0) {
            return
        }

        $stockLock = $null
        try {
            # One person at a time edits the stock, also when items are removed with their stock.
            $stockLock = Lock-ScoutDataFile -Path (Get-ScoutDataFilePath -Entity Stock) -TimeoutSeconds $script:ScoutConfig.Storage.LockTimeoutSeconds
            $itemData = Read-ScoutData -Entity Item
            $stockData = Read-ScoutData -Entity Stock
            $itemsChanged = $false
            $stockChanged = $false

            foreach ($requestedName in $names) {
                $itemIndex = Get-ScoutRecordIndex -List $itemData.Items -KeyProperty 'Name' -Key $requestedName
                if ($itemIndex -lt 0) {
                    $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ItemNotFound' -Category ObjectNotFound -TargetObject $requestedName `
                                -Message "The item '$requestedName' does not exist in the catalogue."))
                    continue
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
                    continue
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

            # First the stock, then the catalogue: if the second step fails, at most an item
            # without stock is left, never stock without an item.
            if ($stockChanged) {
                $null = Save-ScoutData -Entity Stock -Items $stockData.Items -ExpectedVersion $stockData.Version -Lock $stockLock
            }
            if ($itemsChanged) {
                $null = Save-ScoutData -Entity Item -Items $itemData.Items -ExpectedVersion $itemData.Version
            }
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        finally {
            if ($null -ne $stockLock) {
                $stockLock.Dispose()
            }
        }
    }
}
