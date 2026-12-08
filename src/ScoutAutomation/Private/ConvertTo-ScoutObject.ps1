function ConvertTo-ScoutObject {
    <#
    .SYNOPSIS
        Zet een ingelezen JSON-record om naar een getypeerd object.
    .DESCRIPTION
        Zorgt dat elk object dezelfde eigenschappen, datatypes en PSTypeName heeft,
        ongeacht of het uit Windows PowerShell 5.1 of PowerShell 7 komt (die twee
        lezen datums in JSON verschillend in). Samen met ConvertTo-ScoutRecord is dit
        de enige plaats waar het gegevensmodel per type vastligt.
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
                [pscustomobject]@{
                    PSTypeName = $typeName
                    Name       = [string](Get-ScoutPropertyValue -InputObject $InputObject -Name 'Name')
                    StartDate  = ConvertTo-ScoutDateTime -Value (Get-ScoutPropertyValue -InputObject $InputObject -Name 'StartDate')
                    EndDate    = ConvertTo-ScoutDateTime -Value (Get-ScoutPropertyValue -InputObject $InputObject -Name 'EndDate')
                    Location   = [string](Get-ScoutPropertyValue -InputObject $InputObject -Name 'Location' -Default '')
                    Branches   = [string[]]@(Get-ScoutPropertyValue -InputObject $InputObject -Name 'Branches' -Default @() | Where-Object { $_ })
                }
            }
        }
    }
}
