function Read-ScoutCsvFile {
    <#
    .SYNOPSIS
        Reads a CSV file from a leader, however Excel saved it.
    .DESCRIPTION
        Leaders make their request in Excel. Depending on the settings, Excel saves:
          - with ';' (Belgian and Dutch regional settings) or ',' as the delimiter,
          - as "CSV UTF-8" (with BOM) or as plain CSV (Windows-1252).
        This function recognises both automatically, so the leader does not have to do anything.

        Empty lines are skipped. Every row gets its line number from the file (LineNumber, the
        header is line 1), so error messages point to the right line.
    .OUTPUTS
        An object with Headers (column names), Delimiter, DuplicateHeader (name of a column
        that appears twice in the header, otherwise empty) and Rows (the rows that were read).
        A duplicate column is returned instead of throwing an error, so ConvertTo-ScoutRequest
        can report it together with the other problems.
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

    # Determine the encoding: BOM = UTF-8. Without a BOM, first try strict UTF-8. If that
    # fails, it is a "plain" Excel CSV in Windows-1252 (é, ü, ...).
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

    # Keep the non-empty lines with their line number.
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

    # Delimiter: the character that appears most often in the header.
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
    # An empty column name (for example because of a ';' at the end of the line) gets a
    # fixed name, because ConvertFrom-Csv does not accept empty column names.
    for ($i = 0; $i -lt $headers.Count; $i++) {
        if (-not $headers[$i]) {
            $headers[$i] = "Column$($i + 1)"
        }
    }
    # No Select-Object -First: in Windows PowerShell 5.1 it causes an internal
    # StopUpstreamCommandsException that ends up in the caller's -ErrorVariable.
    $duplicates = @($headers | Group-Object | Where-Object Count -gt 1)
    if ($duplicates.Count -gt 0) {
        return [pscustomobject]@{ Headers = $headers; Delimiter = $delimiter; DuplicateHeader = $duplicates[0].Name; Rows = @() }
    }

    $rows = [System.Collections.Generic.List[object]]::new()
    if ($numbered.Count -gt 1) {
        $dataLines = @($numbered | Select-Object -Skip 1)
        # Convert each line separately with the header as -Header: that way the line number
        # always stays with the right row, even if a line only contains delimiters.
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
