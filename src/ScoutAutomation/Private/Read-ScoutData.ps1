function Read-ScoutData {
    <#
    .SYNOPSIS
        Leest alle records van een gegevenstype uit het JSON-bestand.
    .DESCRIPTION
        Geeft een object terug met:
          Items   : bewerkbare lijst van getypeerde objecten
          Version : hash van het bestand op het moment van inlezen
        De versie wordt bij Save-ScoutData teruggegeven om te controleren dat niemand
        anders het bestand intussen gewijzigd heeft.
    .EXAMPLE
        $data = Read-ScoutData -Entity Item
        $data.Items | Format-Table
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Branch', 'Item', 'Stock', 'Activity')]
        [string]
        $Entity
    )

    $path = Get-ScoutDataFilePath -Entity $Entity

    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw (New-ScoutErrorRecord -ErrorId 'DataFileNotFound' -Category ObjectNotFound -TargetObject $path `
                -Message "Het gegevensbestand '$path' bestaat niet. Voer eerst Initialize-ScoutDataStore uit.")
    }

    Write-Verbose "Gegevens inlezen uit '$path'."
    $version = Get-ScoutFileVersion -Path $path
    $text = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)

    $items = [System.Collections.Generic.List[object]]::new()
    if (-not [string]::IsNullOrWhiteSpace($text)) {
        try {
            $parsed = ConvertFrom-Json -InputObject $text -ErrorAction Stop
        }
        catch {
            throw (New-ScoutErrorRecord -ErrorId 'DataFileInvalid' -Category InvalidData -TargetObject $path -Exception $_.Exception `
                    -Message "Het gegevensbestand '$path' bevat geen geldige JSON: $($_.Exception.Message)")
        }

        # foreach in plaats van de pipeline: Windows PowerShell 5.1 geeft een JSON-array
        # als één object door, foreach overloopt de elementen in beide versies correct.
        foreach ($record in $parsed) {
            $items.Add((ConvertTo-ScoutObject -Entity $Entity -InputObject $record))
        }
    }

    [pscustomobject]@{
        Entity  = $Entity
        Path    = $path
        Version = $version
        Items   = $items
    }
}
