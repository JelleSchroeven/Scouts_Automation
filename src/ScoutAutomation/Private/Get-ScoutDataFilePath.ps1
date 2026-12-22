function Get-ScoutDataFilePath {
    <#
    .SYNOPSIS
        Returns the full path of the JSON file of a data type.
    .DESCRIPTION
        Throws an error if no configuration has been loaded yet, so functions never
        silently write to an unexpected folder.
    .EXAMPLE
        Get-ScoutDataFilePath -Entity Item
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Branch', 'Item', 'Stock', 'Activity')]
        [string]
        $Entity
    )

    if ($null -eq $script:ScoutConfig) {
        throw 'No configuration is loaded. Run Import-ScoutConfiguration -Path <path to config.json> first.'
    }

    Join-Path -Path $script:ScoutConfig.Paths.Data -ChildPath $script:ScoutEntity[$Entity].FileName
}
