function Get-ScoutRecordIndex {
    <#
    .SYNOPSIS
        Zoekt de positie van een record in een lijst op basis van zijn sleutel.
    .DESCRIPTION
        Vergelijkt hoofdletterongevoelig ('Schild' en 'schild' zijn hetzelfde artikel).
        Geeft -1 terug als het record niet bestaat.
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
