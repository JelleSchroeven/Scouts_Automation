function Get-ScoutRecordIndex {
    <#
    .SYNOPSIS
        Finds the position of a record in a list by its key.
    .DESCRIPTION
        The comparison is case-insensitive ('Schild' and 'schild' are the same item).
        Returns -1 if the record does not exist.
    .EXAMPLE
        Get-ScoutRecordIndex -List $data.Items -KeyProperty 'Name' -Key 'Schild'
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]
        $List,

        [Parameter(Mandatory)]
        [string]
        $KeyProperty,

        [Parameter(Mandatory)]
        [string]
        $Key
    )

    for ($i = 0; $i -lt $List.Count; $i++) {
        if ([string]::Equals($List[$i].$KeyProperty, $Key, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $i
        }
    }
    return -1
}
