function ConvertTo-ScoutDateTime {
    <#
    .SYNOPSIS
        Zet een datum uit JSON om naar [datetime], cultuuronafhankelijk.
    .DESCRIPTION
        PowerShell 7 maakt van ISO-datums in JSON al een [datetime], Windows PowerShell 5.1
        laat ze als tekst staan. Deze functie aanvaardt beide en gebruikt de invariante
        cultuur, zodat een Belgische (dd/MM) of Amerikaanse (MM/dd) instelling niets uitmaakt.
    .EXAMPLE
        ConvertTo-ScoutDateTime -Value '2027-07-01'
    #>
    [CmdletBinding()]
    [OutputType([datetime])]
    param(
        [Parameter()]
        [AllowNull()]
        [object]
        $Value
    )

    if ($null -eq $Value -or [string]::IsNullOrWhiteSpace([string]$Value)) {
        return $null
    }
    if ($Value -is [datetime]) {
        return $Value
    }

    [datetime]::Parse([string]$Value, [System.Globalization.CultureInfo]::InvariantCulture,
        [System.Globalization.DateTimeStyles]::RoundtripKind)
}
