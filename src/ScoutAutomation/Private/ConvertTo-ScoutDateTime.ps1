function ConvertTo-ScoutDateTime {
    <#
    .SYNOPSIS
        Converts a date from JSON to [datetime], independent of the culture.
    .DESCRIPTION
        PowerShell 7 already turns ISO dates in JSON into a [datetime], Windows PowerShell 5.1
        leaves them as text. This function accepts both and uses the invariant culture, so a
        Belgian (dd/MM) or American (MM/dd) setting makes no difference.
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
