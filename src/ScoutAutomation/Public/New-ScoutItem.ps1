function New-ScoutItem {
    <#
    .SYNOPSIS
        Adds a material item to the catalogue.
    .DESCRIPTION
        Registers a new item with its weight per piece. The weight is used later to calculate
        the total weight of the load.

        The function accepts objects through the pipeline, so a full catalogue can be read from
        a CSV file at once. Dutch column names (Artikel, Categorie, GewichtKg, Eenheid) are
        recognised.

        All items from one pipeline are saved in one write action.
        If an item already exists, an error follows for that item and the other items are
        simply added.
    .PARAMETER Name
        Unique name of the item, for example 'Schild' or 'Tent 6p'.
    .PARAMETER Category
        Category to group items, for example 'Keuken' or 'Spel'. Default 'Algemeen'.
    .PARAMETER WeightKg
        Weight of one piece in kilograms (decimal with a point, for example 2.5).
    .PARAMETER Unit
        Unit in which the item is counted. Default 'stuk'.
    .EXAMPLE
        New-ScoutItem -Name 'Schild' -Category 'Spel' -WeightKg 1.2

        Adds one item.
    .EXAMPLE
        Import-Csv .\examples\catalogus.csv -Delimiter ';' | New-ScoutItem

        Reads a full catalogue from a CSV file (the way Excel saves it in Belgium).
    .EXAMPLE
        New-ScoutItem -Name 'Tent 6p' -WeightKg 18 -WhatIf

        Shows what would happen, without saving anything.
    .INPUTS
        Objects with the properties Name, Category, WeightKg and Unit (or the Dutch aliases).
    .OUTPUTS
        ScoutAutomation.Item, the item that was added.
    .LINK
        Get-ScoutItem
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType('ScoutAutomation.Item')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [Alias('Artikel', 'Naam')]
        [ValidateNotNullOrEmpty()]
        [ValidateLength(1, 64)]
        [string]
        $Name,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('Categorie')]
        [ValidateLength(0, 64)]
        [string]
        $Category = 'Algemeen',

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('GewichtKg', 'Gewicht')]
        [ValidateRange(0, 10000)]
        [double]
        $WeightKg,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('Eenheid')]
        [ValidateLength(0, 32)]
        [string]
        $Unit = 'stuk'
    )

    begin {
        try {
            $data = Read-ScoutData -Entity Item
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        $added = [System.Collections.Generic.List[object]]::new()
    }

    process {
        $Name = $Name.Trim()

        if ((Get-ScoutRecordIndex -List $data.Items -KeyProperty 'Name' -Key $Name) -ge 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ItemAlreadyExists' -Category ResourceExists -TargetObject $Name `
                        -Message "The item '$Name' already exists. Use Set-ScoutItem to change it."))
            return
        }

        # Empty CSV cells get the default value.
        if ([string]::IsNullOrWhiteSpace($Category)) { $Category = 'Algemeen' }
        if ([string]::IsNullOrWhiteSpace($Unit)) { $Unit = 'stuk' }

        $item = ConvertTo-ScoutObject -Entity Item -InputObject ([pscustomobject]@{
                Name     = $Name
                Category = $Category.Trim()
                WeightKg = $WeightKg
                Unit     = $Unit.Trim()
            })

        if ($PSCmdlet.ShouldProcess($Name, "Add item to the catalogue ($WeightKg kg per $Unit)")) {
            $data.Items.Add($item)
            $added.Add($item)
        }
    }

    end {
        if ($added.Count -eq 0) {
            return
        }
        try {
            $null = Save-ScoutData -Entity Item -Items $data.Items -ExpectedVersion $data.Version
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        # Only return after saving succeeded, so the output always matches what is stored.
        $added
    }
}
