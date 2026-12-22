function Get-ScoutFileVersion {
    <#
    .SYNOPSIS
        Returns a version stamp (SHA256 hash) of a file.
    .DESCRIPTION
        Used for optimistic concurrency: the hash is remembered when reading, and checked
        when saving to make sure nobody else changed the file in the meantime. A missing
        file has an empty string as its version.
    .EXAMPLE
        Get-ScoutFileVersion -Path .\data\stock.json
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]
        $Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return ''
    }

    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
}
