function Get-ScoutDataFilePath {
    <#
    .SYNOPSIS
        Geeft het volledige pad naar het JSON-bestand van een gegevenstype.
    .DESCRIPTION
        Gooit een fout als er nog geen configuratie geladen is, zodat functies
        nooit stil naar een onverwachte map schrijven.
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
        throw 'Er is geen configuratie geladen. Voer eerst Import-ScoutConfiguration -Path <pad naar config.json> uit.'
    }

    Join-Path -Path $script:ScoutConfig.Paths.Data -ChildPath $script:ScoutEntity[$Entity].FileName
}
