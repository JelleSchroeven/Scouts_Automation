function Get-ScoutPropertyValue {
    <#
    .SYNOPSIS
        Reads a property of an object, or returns a default value if it is missing.
    .DESCRIPTION
        The module runs with Set-StrictMode -Version Latest, where reading a property that
        does not exist is an error. That is what we want for typing mistakes in the code, but
        a JSON file that was edited by hand can miss a field. This function makes that
        difference explicit.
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
