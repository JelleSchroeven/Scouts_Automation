function Get-ScoutStock {
    <#
    .SYNOPSIS
        Gets the stock of material items.
    .DESCRIPTION
        Returns the quantity in stock and the time of the last change for each item. With
        -IncludeMissing, items from the catalogue without a stock record are shown too (with
        quantity 0), which is a handy way to see what has
        never been counted.
    .PARAMETER ItemName
        Name of the item. Wildcards are allowed.
    .PARAMETER IncludeMissing
        Also shows catalogue items without a stock record, with quantity 0.
    .EXAMPLE
        Get-ScoutStock

        Shows the full stock.
    .EXAMPLE
        Get-ScoutStock -IncludeMissing | Where-Object Quantity -eq 0

        Shows all items of which nothing is in stock.
    .EXAMPLE
        Get-ScoutItem -Category Keuken | Get-ScoutStock

        Shows the stock of all kitchen items.
    .INPUTS
        Objects with a property Name or ItemName, for example from Get-ScoutItem.
    .OUTPUTS
        ScoutAutomation.Stock
    .LINK
        Set-ScoutStock
    #>
    [CmdletBinding()]
    [OutputType('ScoutAutomation.Stock')]
    param(
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Name', 'Artikel')]
        [SupportsWildcards()]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $ItemName,

        [Parameter()]
        [switch]
        $IncludeMissing
    )

    begin {
        try {
            $stock = [System.Collections.Generic.List[object]]::new((Read-ScoutData -Entity Stock).Items)

            if ($IncludeMissing) {
                foreach ($item in (Read-ScoutData -Entity Item).Items) {
                    if ((Get-ScoutRecordIndex -List $stock -KeyProperty 'ItemName' -Key $item.Name) -lt 0) {
                        $stock.Add((ConvertTo-ScoutObject -Entity Stock -InputObject ([pscustomobject]@{
                                        ItemName = $item.Name
                                        Quantity = 0
                                    })))
                    }
                }
            }
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
    }

    process {
        if (-not $ItemName) {
            $stock
            return
        }

        foreach ($pattern in $ItemName) {
            $found = @($stock | Where-Object { $_.ItemName -like $pattern })
            $found

            if ($found.Count -eq 0 -and -not [WildcardPattern]::ContainsWildcardCharacters($pattern)) {
                $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'StockNotFound' -Category ObjectNotFound -TargetObject $pattern `
                            -Message "No stock is registered for '$pattern'. Use -IncludeMissing or Set-ScoutStock."))
            }
        }
    }
}
