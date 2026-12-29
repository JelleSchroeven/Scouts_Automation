function ConvertTo-ScoutDecimal {
    <#
    .SYNOPSIS
        Converts a double to the decimal number a person would write down.
    .DESCRIPTION
        A double cannot store 0.1 exactly. A direct cast to decimal keeps that small error in
        recent .NET versions (0.1000000000000000055...), but not in Windows PowerShell 5.1.
        Converting through text gives exactly 0.1 in both.
    .EXAMPLE
        ConvertTo-ScoutDecimal -Value 0.1
    #>
    [CmdletBinding()]
    [OutputType([decimal])]
    param(
        [Parameter(Mandatory)]
        [double]
        $Value
    )

    $culture = [System.Globalization.CultureInfo]::InvariantCulture
    [decimal]::Parse($Value.ToString($culture), [System.Globalization.NumberStyles]::Float, $culture)
}
