function ConvertTo-ScoutShoppingList {
    <#
    .SYNOPSIS
        Converts the stock check of one activity to the rows of the shopping list.
    .DESCRIPTION
        One row per item that is short. The shortage comes from Test-ScoutStock and is not
        calculated again here. The column names are Dutch, because the leaders read the list.
        'Gekocht' is empty: the leaders tick it on paper.

        If nothing is short, there is one row with the text 'Niets te kopen', so the list
        is still written and replaces an older one.

        This function only builds the rows, it writes no file.
    .OUTPUTS
        Objects with Gekocht, Artikel, Nodig, 'In voorraad' and 'Te kopen'.
    .EXAMPLE
        ConvertTo-ScoutShoppingList -StockCheck $checkOfOneActivity
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        # Output of Test-ScoutStock for one activity. Mandatory also refuses an empty list:
        # without a stock check the list may never say 'Niets te kopen'.
        [Parameter(Mandatory)]
        [PSTypeName('ScoutAutomation.StockCheck')]
        [object[]]
        $StockCheck
    )

    $shortages = @($StockCheck | Where-Object { $_.Shortage -gt 0 })

    if ($shortages.Count -eq 0) {
        return [pscustomobject]@{
            'Gekocht'     = ''
            'Artikel'     = 'Niets te kopen'
            'Nodig'       = ''
            'In voorraad' = ''
            'Te kopen'    = ''
        }
    }

    foreach ($line in $shortages) {
        [pscustomobject]@{
            'Gekocht'     = ''
            'Artikel'     = $line.ItemName
            'Nodig'       = $line.Needed
            'In voorraad' = $line.InStock
            'Te kopen'    = $line.Shortage
        }
    }
}
