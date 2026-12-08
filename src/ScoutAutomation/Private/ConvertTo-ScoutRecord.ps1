function ConvertTo-ScoutRecord {
    <#
    .SYNOPSIS
        Zet een getypeerd object om naar een eenvoudig record om als JSON op te slaan.
    .DESCRIPTION
        Tegenhanger van ConvertTo-ScoutObject. Datums worden als ISO 8601-tekst bewaard
        zodat het bestand leesbaar blijft en in elke PowerShell-versie hetzelfde is.
    .EXAMPLE
        $items | ConvertTo-ScoutRecord -Entity Item
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Branch', 'Item', 'Stock', 'Activity')]
        [string]
        $Entity,

        [Parameter(Mandatory, ValueFromPipeline)]
        [object]
        $InputObject
    )

    process {
        switch ($Entity) {
            'Branch' {
                [ordered]@{
                    Name        = $InputObject.Name
                    Description = $InputObject.Description
                }
            }
            'Item' {
                [ordered]@{
                    Name     = $InputObject.Name
                    Category = $InputObject.Category
                    WeightKg = $InputObject.WeightKg
                    Unit     = $InputObject.Unit
                }
            }
            'Stock' {
                $lastUpdated = $null
                if ($InputObject.LastUpdated) {
                    $lastUpdated = $InputObject.LastUpdated.ToString('o', [System.Globalization.CultureInfo]::InvariantCulture)
                }
                [ordered]@{
                    ItemName    = $InputObject.ItemName
                    Quantity    = $InputObject.Quantity
                    LastUpdated = $lastUpdated
                }
            }
            'Activity' {
                [ordered]@{
                    Name      = $InputObject.Name
                    StartDate = $InputObject.StartDate.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
                    EndDate   = $InputObject.EndDate.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
                    Location  = $InputObject.Location
                    Branches  = @($InputObject.Branches)
                }
            }
        }
    }
}
