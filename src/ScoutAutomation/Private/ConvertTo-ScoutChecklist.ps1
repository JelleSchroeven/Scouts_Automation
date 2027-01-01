function ConvertTo-ScoutChecklist {
    <#
    .SYNOPSIS
        Converts the combined need of one activity to the text of the checklist (CSV).
    .DESCRIPTION
        One row per item: a box to tick, the item, the quantity and all branches that need it.
        The column names are Dutch, because the leaders read this file. The delimiter is ';',
        which Excel expects with Belgian regional settings.
        This function only builds the text, Export-ScoutReport writes the file.
    .OUTPUTS
        The CSV text.
    .EXAMPLE
        ConvertTo-ScoutChecklist -Need $linesOfOneActivity
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        # Output of Merge-ScoutRequest for one activity.
        [Parameter(Mandatory)]
        [object[]]
        $Need
    )

    $rows = foreach ($line in $Need) {
        [pscustomobject]@{
            Afgevinkt = '[ ]'
            Artikel   = $line.ItemName
            Aantal    = $line.Quantity
            # A list in a CSV cell would show as 'System.Object[]', so make it one text.
            Takken    = $line.RequestedBy -join ', '
        }
    }

    # Windows PowerShell 5.1 starts with a line '#TYPE ...' that does not belong in the report.
    # -NoTypeInformation would remove it, but gives a warning in new versions of PowerShell 7.
    $csvLines = $rows | ConvertTo-Csv -Delimiter ';' | Where-Object { $_ -notlike '#TYPE*' }
    $csvLines -join [Environment]::NewLine
}
