function Get-ScoutReportFileName {
    <#
    .SYNOPSIS
        Builds the file name of a report for one activity.
    .DESCRIPTION
        The name is '<report>_<activity>.<extension>', for example
        'checklist_Zomerkamp 2027.csv'.

        Characters that Windows does not allow in a file name are replaced by '%' and their
        hexadecimal code, as in a URL: 'Kamp A/B' becomes 'Kamp A%2FB'. The '%' itself is
        replaced too (%25). That way two different activities never get the same file name.

        Requests without an activity get '<report> (zonder activiteit).<extension>'. There is
        no '_' after the report name, so no activity can ever have this file name.
    .OUTPUTS
        The file name, without a folder.
    .EXAMPLE
        Get-ScoutReportFileName -Report 'checklist' -Activity 'Zomerkamp 2027' -Extension 'csv'
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]
        $Report,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]
        $Activity,

        [Parameter(Mandatory)]
        [string]
        $Extension
    )

    if (-not $Activity) {
        return "$Report (zonder activiteit).$Extension"
    }

    # \x00-\x1F are control characters such as a tab. X2 = hexadecimal, two digits.
    $safeName = [regex]::Replace($Activity, '[\\/:*?"<>|%\x00-\x1F]', {
            param($match)
            '%{0:X2}' -f [int][char]$match.Value
        })
    "${Report}_$safeName.$Extension"
}
