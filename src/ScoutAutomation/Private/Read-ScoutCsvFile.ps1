function Read-ScoutCsvFile {
    <#
    .SYNOPSIS
        Leest een CSV-bestand van een leider in, ongeacht hoe Excel het bewaard heeft.
    .DESCRIPTION
        Leiders maken hun aanvraag in Excel. Afhankelijk van de instellingen bewaart Excel:
          - met ';' (Belgische en Nederlandse landinstellingen) of ',' als scheidingsteken,
          - als "CSV UTF-8" (met BOM) of als gewone CSV (Windows-1252).
        Deze functie herkent beide automatisch, zodat de leider daar niets voor moet doen.

        Lege regels worden overgeslagen. Elke rij krijgt het regelnummer uit het bestand
        (LineNumber, de kopregel is regel 1), zodat foutmeldingen naar de juiste regel wijzen.
    .OUTPUTS
        Een object met Headers (kolomnamen), Delimiter, DuplicateHeader (naam van een kolom
        die twee keer in de kopregel staat, anders leeg) en Rows (de ingelezen rijen).
        Een dubbele kolom wordt teruggegeven in plaats van een fout te gooien, zodat
        ConvertTo-ScoutRequest ze samen met de andere problemen kan melden.
    .EXAMPLE
        $csv = Read-ScoutCsvFile -Path .\inbox\wouters.csv
        $csv.Rows | Format-Table
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]
        $Path
    )

    $bytes = [System.IO.File]::ReadAllBytes($Path)

    # Codering bepalen: BOM = UTF-8. Zonder BOM eerst strikt als UTF-8 proberen,
    # lukt dat niet, dan is het een "gewone" Excel-CSV in Windows-1252 (é, ü, ...).
    $hasBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
    if ($hasBom) {
        $text = [System.Text.Encoding]::UTF8.GetString($bytes, 3, $bytes.Length - 3)
    }
    else {
        try {
            $strictUtf8 = [System.Text.UTF8Encoding]::new($false, $true)
            $text = $strictUtf8.GetString($bytes)
        }
        catch [System.Text.DecoderFallbackException] {
            $text = [System.Text.Encoding]::GetEncoding(1252).GetString($bytes)
        }
    }

    # Niet-lege regels bijhouden met hun regelnummer.
    $lines = $text -split '\r?\n'
    $numbered = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if (-not [string]::IsNullOrWhiteSpace($lines[$i])) {
            $numbered.Add([pscustomobject]@{ LineNumber = $i + 1; Text = $lines[$i] })
        }
    }

    if ($numbered.Count -eq 0) {
        return [pscustomobject]@{ Headers = @(); Delimiter = ','; DuplicateHeader = ''; Rows = @() }
    }

    # Scheidingsteken: het teken dat het vaakst in de kopregel voorkomt.
    $headerLine = $numbered[0].Text
    $delimiter = ','
    $best = 0
    foreach ($candidate in ';', ',', "`t") {
        $count = @($headerLine.ToCharArray() | Where-Object { $_ -eq $candidate[0] }).Count
        if ($count -gt $best) {
            $best = $count
            $delimiter = $candidate
        }
    }

    $headers = @($headerLine.Split($delimiter[0]) | ForEach-Object { $_.Trim().Trim('"').Trim() })
    # Een lege kolomnaam (bijvoorbeeld door een ';' op het einde van de regel) krijgt een
    # vaste naam, want ConvertFrom-Csv aanvaardt geen lege kolomnamen.
    for ($i = 0; $i -lt $headers.Count; $i++) {
        if (-not $headers[$i]) {
            $headers[$i] = "Kolom$($i + 1)"
        }
    }
    # Geen Select-Object -First: dat geeft in Windows PowerShell 5.1 een interne
    # StopUpstreamCommandsException die in -ErrorVariable van de aanroeper terechtkomt.
    $duplicates = @($headers | Group-Object | Where-Object Count -gt 1)
    if ($duplicates.Count -gt 0) {
        return [pscustomobject]@{ Headers = $headers; Delimiter = $delimiter; DuplicateHeader = $duplicates[0].Name; Rows = @() }
    }

    $rows = [System.Collections.Generic.List[object]]::new()
    if ($numbered.Count -gt 1) {
        $dataLines = @($numbered | Select-Object -Skip 1)
        # Elke regel apart omzetten met de kopregel als -Header: zo blijft het regelnummer
        # zeker bij de juiste rij, ook als een regel enkel scheidingstekens bevat.
        foreach ($line in $dataLines) {
            $parsed = @(ConvertFrom-Csv -InputObject $line.Text -Delimiter $delimiter -Header $headers)
            if ($parsed.Count -eq 0) {
                continue
            }
            $row = $parsed[0]
            $values = @($row.PSObject.Properties | ForEach-Object { [string]$_.Value } | Where-Object { $_.Trim() })
            if ($values.Count -eq 0) {
                continue
            }
            $row | Add-Member -NotePropertyName 'LineNumber' -NotePropertyValue $line.LineNumber
            $rows.Add($row)
        }
    }

    [pscustomobject]@{
        Headers         = $headers
        Delimiter       = $delimiter
        DuplicateHeader = ''
        Rows            = $rows.ToArray()
    }
}
