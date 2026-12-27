function Test-ScoutStock {
    <#
    .SYNOPSIS
        Compares the combined need of each activity with the stock: what are we short of?
    .DESCRIPTION
        Takes the output of Merge-ScoutRequest (the combined need per activity and item) and
        looks up the stock of each item in stock.json. The shortage is the need minus the
        stock, and never lower than 0:

            Item       Needed  InStock  Shortage
            Schild          6        8         0
            Tent 6p         8        6         2
            Slaapmat       10        0        10

        An item without a stock record (never counted) counts as 0 in stock, so everything
        that is needed of it is short.

        Like Merge-ScoutRequest, the check works per activity: every activity is compared
        with the full stock, because material comes back after the camp. For the same reason
        the function only reads: it never subtracts anything from the stock.

        Every item is returned, also the ones without a shortage, so the result doubles as
        an overview. To keep only the shortages, filter on Shortage -gt 0.

        Known limitation: two activities that take place at the same time are each compared
        with the full stock, so together they may need more than the stock without a warning.
    .PARAMETER InputObject
        The combined need (ScoutAutomation.MergedRequestLine), as Merge-ScoutRequest returns it.
    .EXAMPLE
        Import-ScoutRequest | Merge-ScoutRequest | Test-ScoutStock

        Shows per activity and item what is needed, what is in stock and what is short.
    .EXAMPLE
        Import-ScoutRequest | Merge-ScoutRequest | Test-ScoutStock | Where-Object Shortage -gt 0

        Shows only the items that are short.
    .EXAMPLE
        Receive-ScoutRequest | Merge-ScoutRequest | Test-ScoutStock | Format-Table Activity, ItemName, Needed, InStock, Shortage

        Processes the inbox and checks the valid requests against the stock.
    .INPUTS
        ScoutAutomation.MergedRequestLine.
    .OUTPUTS
        ScoutAutomation.StockCheck: Activity, ItemName, Needed, InStock, Shortage and
        HighestRequestBy (passed on from Merge-ScoutRequest).
    .LINK
        Merge-ScoutRequest
    .LINK
        Get-ScoutStock
    #>
    [CmdletBinding()]
    [OutputType('ScoutAutomation.StockCheck')]
    param(
        # AllowEmptyCollection: -InputObject @() (nothing requested) is not an error.
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [AllowEmptyCollection()]
        [PSTypeName('ScoutAutomation.MergedRequestLine')]
        [object[]]
        $InputObject
    )

    begin {
        # Read the stock once, not once per item. The hashtable ignores case in its keys.
        try {
            $stockRecords = (Read-ScoutData -Entity Stock).Items
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }

        $stockByItem = @{}
        foreach ($record in $stockRecords) {
            $stockByItem[$record.ItemName] = [int]$record.Quantity
        }
    }

    process {
        # Merge-ScoutRequest already returns one line per activity + item, so every line can
        # be checked and passed on right away. Nothing has to be collected until the end.
        foreach ($line in $InputObject) {
            $inStock = 0
            if ($stockByItem.ContainsKey($line.ItemName)) {
                $inStock = $stockByItem[$line.ItemName]
            }
            else {
                Write-Verbose "No stock record for '$($line.ItemName)': it counts as 0 in stock."
            }

            [pscustomobject]@{
                PSTypeName       = 'ScoutAutomation.StockCheck'
                Activity         = $line.Activity
                ItemName         = $line.ItemName
                Needed           = $line.Quantity
                InStock          = $inStock
                Shortage         = [Math]::Max(0, $line.Quantity - $inStock)
                HighestRequestBy = $line.HighestRequestBy
            }
        }
    }
}
