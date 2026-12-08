function Get-ScoutPropertyValue {
    <#
    .SYNOPSIS
        Leest een eigenschap van een object, of een standaardwaarde als ze ontbreekt.
    .DESCRIPTION
        De module draait met Set-StrictMode -Version Latest. Daarin geeft het opvragen van
        een eigenschap die niet bestaat een fout. Dat is gewenst voor tikfouten in de code,
        maar een JSON-bestand dat met de hand bewerkt werd, kan een veld missen.
        Deze functie maakt dat onderscheid expliciet.
    .EXAMPLE
        Get-ScoutPropertyValue -InputObject $record -Name 'Description' -Default ''
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]
        $InputObject,

        [Parameter(Mandatory)]
        [string]
        $Name,

        [Parameter()]
        [object]
        $Default = $null
    )

    if ($null -eq $InputObject) {
        return $Default
    }

    $property = $InputObject.PSObject.Properties[$Name]
    if ($null -eq $property -or $null -eq $property.Value) {
        return $Default
    }
    return $property.Value
}
