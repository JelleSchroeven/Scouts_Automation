function Set-ScoutItem {
    <#
    .SYNOPSIS
        Changes an existing material item in the catalogue.
    .DESCRIPTION
        Changes the category, weight or unit of an item. Only the given parameters are
        changed, the rest is kept.
        The name is the key and cannot be changed (remove the item and create a new one, so
        the stock does not end up under another name unnoticed).
    .PARAMETER Name
        Name of the item to change.
    .PARAMETER Category
        New category.
    .PARAMETER WeightKg
        New weight per piece in kilograms.
    .PARAMETER Unit
        New unit.
    .PARAMETER PassThru
        Returns the changed item.
    .EXAMPLE
        Set-ScoutItem -Name 'Tent 6p' -WeightKg 21.5

        Changes the weight of a tent.
    .EXAMPLE
        Get-ScoutItem -Category 'Spel' | Set-ScoutItem -Category 'Spelmateriaal' -WhatIf

        Shows which items would get a new category.
    .INPUTS
        Objects with a property Name, for example from Get-ScoutItem.
    .OUTPUTS
        ScoutAutomation.Item, only with -PassThru.
    .LINK
        Get-ScoutItem
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType('ScoutAutomation.Item')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Artikel', 'ItemName')]
        [ValidateNotNullOrEmpty()]
        [string]
        $Name,

        [Parameter()]
        [Alias('Categorie')]
        [ValidateNotNullOrEmpty()]
        [ValidateLength(1, 64)]
        [string]
        $Category,

        [Parameter()]
        [Alias('GewichtKg', 'Gewicht')]
        [ValidateRange(0, 10000)]
        [double]
        $WeightKg,

        [Parameter()]
        [Alias('Eenheid')]
        [ValidateNotNullOrEmpty()]
        [ValidateLength(1, 32)]
        [string]
        $Unit,

        [Parameter()]
        [switch]
        $PassThru
    )

    begin {
        try {
            $data = Read-ScoutData -Entity Item
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        $updated = [System.Collections.Generic.List[object]]::new()
    }

    process {
        $index = Get-ScoutRecordIndex -List $data.Items -KeyProperty 'Name' -Key $Name
        if ($index -lt 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ItemNotFound' -Category ObjectNotFound -TargetObject $Name `
                        -Message "The item '$Name' does not exist in the catalogue."))
            return
        }

        $item = $data.Items[$index]
        $changes = [System.Collections.Generic.List[string]]::new()
        if ($PSBoundParameters.ContainsKey('Category')) { $changes.Add("category '$Category'") }
        if ($PSBoundParameters.ContainsKey('WeightKg')) { $changes.Add("weight $WeightKg kg") }
        if ($PSBoundParameters.ContainsKey('Unit')) { $changes.Add("unit '$Unit'") }

        if ($changes.Count -eq 0) {
            Write-Warning "No changes given for '$($item.Name)'. Use -Category, -WeightKg or -Unit."
            return
        }

        if ($PSCmdlet.ShouldProcess($item.Name, "Change item: $($changes -join ', ')")) {
            if ($PSBoundParameters.ContainsKey('Category')) { $item.Category = $Category.Trim() }
            if ($PSBoundParameters.ContainsKey('WeightKg')) { $item.WeightKg = $WeightKg }
            if ($PSBoundParameters.ContainsKey('Unit')) { $item.Unit = $Unit.Trim() }
            $updated.Add($item)
        }
    }

    end {
        if ($updated.Count -eq 0) {
            return
        }
        try {
            $null = Save-ScoutData -Entity Item -Items $data.Items -ExpectedVersion $data.Version
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        if ($PassThru) {
            $updated
        }
    }
}
