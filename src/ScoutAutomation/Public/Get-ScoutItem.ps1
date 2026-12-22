function Get-ScoutItem {
    <#
    .SYNOPSIS
        Gets material items from the catalogue.
    .DESCRIPTION
        Returns the items in the catalogue, with their category, weight per piece and unit.
        Without parameters all items are shown. -Name and -Category filter the result,
        wildcards (* and ?) are allowed.
    .PARAMETER Name
        Name of the item. Wildcards are allowed. Case-insensitive.
    .PARAMETER Category
        Only items in this category. Wildcards are allowed.
    .EXAMPLE
        Get-ScoutItem

        Shows the full catalogue.
    .EXAMPLE
        Get-ScoutItem -Name 'Tent*'

        Shows all items with a name that starts with 'Tent'.
    .EXAMPLE
        Get-ScoutItem -Category Keuken | Measure-Object -Property WeightKg -Sum

        Calculates the total weight of one piece of every kitchen item.
    .INPUTS
        System.String. Names can be passed through the pipeline.
    .OUTPUTS
        ScoutAutomation.Item
    .LINK
        New-ScoutItem
    .LINK
        Set-ScoutItem
    .LINK
        Remove-ScoutItem
    #>
    [CmdletBinding()]
    [OutputType('ScoutAutomation.Item')]
    param(
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Artikel', 'ItemName')]
        [SupportsWildcards()]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $Name,

        [Parameter()]
        [SupportsWildcards()]
        [ValidateNotNullOrEmpty()]
        [string]
        $Category
    )

    begin {
        try {
            $items = (Read-ScoutData -Entity Item).Items
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }

        if ($Category) {
            $items = @($items | Where-Object { $_.Category -like $Category })
        }
    }

    process {
        if (-not $Name) {
            $items
            return
        }

        foreach ($pattern in $Name) {
            $found = @($items | Where-Object { $_.Name -like $pattern })
            $found

            # An exact name that does not exist is an error, a search pattern without results is not.
            if ($found.Count -eq 0 -and -not [WildcardPattern]::ContainsWildcardCharacters($pattern)) {
                $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ItemNotFound' -Category ObjectNotFound -TargetObject $pattern `
                            -Message "The item '$pattern' does not exist in the catalogue."))
            }
        }
    }
}
