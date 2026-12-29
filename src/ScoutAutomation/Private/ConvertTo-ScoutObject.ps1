function ConvertTo-ScoutObject {
    <#
    .SYNOPSIS
        Converts a JSON record that was read to a typed object.
    .DESCRIPTION
        Makes sure every object has the same properties, data types and PSTypeName, whether it
        comes from Windows PowerShell 5.1 or PowerShell 7 (those two read dates in JSON
        differently). Together with ConvertTo-ScoutRecord this is the only place where the
        data model of each type is defined.
    .EXAMPLE
        $json | ConvertFrom-Json | ConvertTo-ScoutObject -Entity Item
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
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
        $typeName = $script:ScoutEntity[$Entity].TypeName

        switch ($Entity) {
            'Branch' {
                [pscustomobject]@{
                    PSTypeName  = $typeName
                    Name        = [string](Get-ScoutPropertyValue -InputObject $InputObject -Name 'Name')
                    Description = [string](Get-ScoutPropertyValue -InputObject $InputObject -Name 'Description' -Default '')
                }
            }
            'Item' {
                [pscustomobject]@{
                    PSTypeName = $typeName
                    Name       = [string](Get-ScoutPropertyValue -InputObject $InputObject -Name 'Name')
                    Category   = [string](Get-ScoutPropertyValue -InputObject $InputObject -Name 'Category' -Default 'Algemeen')
                    WeightKg   = [double](Get-ScoutPropertyValue -InputObject $InputObject -Name 'WeightKg' -Default 0)
                    Unit       = [string](Get-ScoutPropertyValue -InputObject $InputObject -Name 'Unit' -Default 'stuk')
                }
            }
            'Stock' {
                [pscustomobject]@{
                    PSTypeName  = $typeName
                    ItemName    = [string](Get-ScoutPropertyValue -InputObject $InputObject -Name 'ItemName')
                    Quantity    = [int](Get-ScoutPropertyValue -InputObject $InputObject -Name 'Quantity' -Default 0)
                    LastUpdated = ConvertTo-ScoutDateTime -Value (Get-ScoutPropertyValue -InputObject $InputObject -Name 'LastUpdated')
                }
            }
            'Activity' {
                # Empty (null) means: no truck chosen yet, the maximum from the configuration applies.
                $maxLoadKg = [double](Get-ScoutPropertyValue -InputObject $InputObject -Name 'MaxLoadKg' -Default 0)
                if ($maxLoadKg -le 0) {
                    $maxLoadKg = $null
                }
                [pscustomobject]@{
                    PSTypeName = $typeName
                    Name       = [string](Get-ScoutPropertyValue -InputObject $InputObject -Name 'Name')
                    StartDate  = ConvertTo-ScoutDateTime -Value (Get-ScoutPropertyValue -InputObject $InputObject -Name 'StartDate')
                    EndDate    = ConvertTo-ScoutDateTime -Value (Get-ScoutPropertyValue -InputObject $InputObject -Name 'EndDate')
                    Location   = [string](Get-ScoutPropertyValue -InputObject $InputObject -Name 'Location' -Default '')
                    Branches   = [string[]]@(Get-ScoutPropertyValue -InputObject $InputObject -Name 'Branches' -Default @() | Where-Object { $_ })
                    MaxLoadKg  = $maxLoadKg
                }
            }
        }
    }
}
