function Get-ScoutFileVersion {
    <#
    .SYNOPSIS
        Geeft een versiestempel (SHA256-hash) van een bestand.
    .DESCRIPTION
        Wordt gebruikt voor optimistische concurrency: bij het inlezen onthouden we de
        hash, bij het opslaan controleren we of het bestand intussen niet door iemand
        anders gewijzigd werd. Een ontbrekend bestand heeft als versie een lege string.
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
