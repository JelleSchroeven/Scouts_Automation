function ConvertTo-ScoutRequest {
    <#
    .SYNOPSIS
        Controleert de rijen van één aanvraagbestand en zet ze om naar een aanvraag.
    .DESCRIPTION
        Een aanvraagbestand is de materiaallijst van één tak. Deze functie controleert:
          - de verplichte kolommen Artikel en Aantal (Engelse namen mogen ook),
          - dat er minstens één rij is,
          - de tak: uit de kolom Tak, of als die kolom ontbreekt uit de bestandsnaam
            (wouters.csv, Wouters_zomerkamp.csv, ...). Alle rijen moeten over dezelfde,
            bestaande tak gaan,
          - dat elk artikel in de catalogus staat en maar één keer voorkomt,
          - dat elk aantal een geheel getal groter dan 0 is,
          - als er een kolom Activiteit is: dat de activiteit bestaat en de tak eraan deelneemt.
        Ook een kolom die twee keer in de kopregel staat, wordt gemeld.
        Alle problemen worden verzameld in plaats van te stoppen bij het eerste, zodat de
        leider in één keer ziet wat er aangepast moet worden.

        Namen worden hoofdletterongevoelig vergeleken en in de schrijfwijze uit de
        takkenlijst, catalogus of activiteitenlijst bewaard.
    .OUTPUTS
        Een object met Request (de aanvraag, of $null) en Problems (lijst met foutmeldingen).
        De aanvraag vermeldt in BranchSource of de tak uit de kolom (Column) of uit de
        bestandsnaam (FileName) komt.
    .EXAMPLE
        $csv = Read-ScoutCsvFile -Path $path
        $result = ConvertTo-ScoutRequest -Csv $csv -Path $path -KnownBranch $branches -KnownItem $catalog -KnownActivity $activities
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]
        $Csv,

        [Parameter(Mandatory)]
        [string]
        $Path,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]
        $KnownBranch,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]
        $KnownItem,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]
        $KnownActivity
    )

    $problems = [System.Collections.Generic.List[string]]::new()

    if ($Csv.DuplicateHeader) {
        $problems.Add("De kolom '$($Csv.DuplicateHeader)' staat meer dan één keer in de kopregel.")
        return [pscustomobject]@{ Request = $null; Problems = $problems }
    }

    # Kolomnamen: Nederlands zoals in Excel, Engels mag ook. Hoofdletters maken niet uit.
    $columnAliases = [ordered]@{
        Branch   = 'Tak', 'Branch'
        Item     = 'Artikel', 'Item', 'ItemName'
        Quantity = 'Aantal', 'Quantity'
        Activity = 'Activiteit', 'Activity'
    }
    $columns = @{}
    foreach ($key in $columnAliases.Keys) {
        foreach ($header in $Csv.Headers) {
            if ($columnAliases[$key] -contains $header) {
                $columns[$key] = $header
                break
            }
        }
    }

    foreach ($required in 'Item', 'Quantity') {
        if (-not $columns.ContainsKey($required)) {
            $problems.Add("De kolom '$($columnAliases[$required][0])' ontbreekt. Verwachte kopregel: Tak;Artikel;Aantal (Tak en ;Activiteit zijn optioneel).")
        }
    }
    if ($problems.Count -gt 0) {
        return [pscustomobject]@{ Request = $null; Problems = $problems }
    }

    if ($Csv.Rows.Count -eq 0) {
        $problems.Add('Het bestand bevat geen aanvraagregels, enkel een kopregel of niets.')
        return [pscustomobject]@{ Request = $null; Problems = $problems }
    }

    # Tak: uit de kolom Tak, of anders uit de bestandsnaam. Eén bestand = één tak.
    $branch = $null
    $hasBranchColumn = $columns.ContainsKey('Branch')
    if ($hasBranchColumn) {
        $branchSource = 'Column'
        $branchNames = @($Csv.Rows | ForEach-Object { ([string]$_.($columns.Branch)).Trim() } | Where-Object { $_ } | Sort-Object -Unique)
    }
    else {
        # De bestandsnaam is de tak ('wouters.csv') of begint ermee, gevolgd door
        # '-', '_', '.' of een spatie ('Wouters_zomerkamp.csv'). Langste naam eerst,
        # zodat bijvoorbeeld 'Jonggivers' niet als 'Jong' herkend wordt.
        $branchSource = 'FileName'
        $baseName = [System.IO.Path]::GetFileNameWithoutExtension($Path).Trim()
        $branchNames = @()
        foreach ($known in ($KnownBranch | Sort-Object -Property { $_.Name.Length } -Descending)) {
            $isMatch = [string]::Equals($baseName, $known.Name, [System.StringComparison]::OrdinalIgnoreCase) -or
            ($baseName.Length -gt $known.Name.Length -and
                $baseName.StartsWith($known.Name, [System.StringComparison]::OrdinalIgnoreCase) -and
                '-', '_', '.', ' ' -contains [string]$baseName[$known.Name.Length])
            if ($isMatch) {
                $branchNames = @($known.Name)
                break
            }
        }
        if ($branchNames.Count -eq 0) {
            $problems.Add("Er is geen kolom Tak en de bestandsnaam '$([System.IO.Path]::GetFileName($Path))' begint niet met een bekende tak. Voeg een kolom Tak toe of noem het bestand naar de tak, bijvoorbeeld 'Wouters.csv'. Bekende takken: $(($KnownBranch | ForEach-Object Name) -join ', ').")
        }
    }

    if ($branchNames.Count -eq 0) {
        # Zonder kolom Tak werd het probleem hierboven al gemeld.
        if ($hasBranchColumn) {
            $problems.Add('Er is geen tak ingevuld in de kolom Tak.')
        }
    }
    elseif ($branchNames.Count -gt 1) {
        $problems.Add("Een aanvraagbestand mag maar over één tak gaan, maar dit bestand bevat: $($branchNames -join ', '). Maak een apart bestand per tak.")
    }
    else {
        $index = Get-ScoutRecordIndex -List $KnownBranch -KeyProperty 'Name' -Key $branchNames[0]
        if ($index -lt 0) {
            $problems.Add("De tak '$($branchNames[0])' bestaat niet. Bekende takken: $(($KnownBranch | ForEach-Object Name) -join ', ').")
        }
        else {
            $branch = $KnownBranch[$index].Name
        }
    }

    # Activiteit (optioneel): één waarde voor het hele bestand.
    $activity = ''
    if ($columns.ContainsKey('Activity')) {
        $activityNames = @($Csv.Rows | ForEach-Object { ([string]$_.($columns.Activity)).Trim() } | Where-Object { $_ } | Sort-Object -Unique)
        if ($activityNames.Count -gt 1) {
            $problems.Add("Een aanvraagbestand mag maar over één activiteit gaan, maar dit bestand bevat: $($activityNames -join ', ').")
        }
        elseif ($activityNames.Count -eq 1) {
            $index = Get-ScoutRecordIndex -List $KnownActivity -KeyProperty 'Name' -Key $activityNames[0]
            if ($index -lt 0) {
                $problems.Add("De activiteit '$($activityNames[0])' bestaat niet.")
            }
            else {
                $activity = $KnownActivity[$index].Name
                $participants = @($KnownActivity[$index].Branches)
                if ($branch -and -not ($participants -contains $branch)) {
                    $problems.Add("De tak '$branch' neemt niet deel aan '$activity' (deelnemers: $($participants -join ', ')).")
                }
            }
        }
    }

    # Regels: artikel en aantal per rij.
    $lines = [System.Collections.Generic.List[object]]::new()
    $seen = @{}
    foreach ($row in $Csv.Rows) {
        $lineNumber = $row.LineNumber
        $itemText = ([string]$row.($columns.Item)).Trim()
        $quantityText = ([string]$row.($columns.Quantity)).Trim()
        if ($hasBranchColumn -and -not ([string]$row.($columns.Branch)).Trim()) {
            $problems.Add("Regel ${lineNumber}: de tak is niet ingevuld.")
        }

        $itemName = $null
        if (-not $itemText) {
            $problems.Add("Regel ${lineNumber}: het artikel is niet ingevuld.")
        }
        else {
            $index = Get-ScoutRecordIndex -List $KnownItem -KeyProperty 'Name' -Key $itemText
            if ($index -lt 0) {
                $problems.Add("Regel ${lineNumber}: het artikel '$itemText' staat niet in de catalogus.")
            }
            else {
                $itemName = $KnownItem[$index].Name
                if ($seen.ContainsKey($itemName)) {
                    $problems.Add("Regel ${lineNumber}: het artikel '$itemName' staat al op regel $($seen[$itemName]). Zet elk artikel maar één keer in de lijst.")
                    $itemName = $null
                }
                else {
                    $seen[$itemName] = $lineNumber
                }
            }
        }

        $quantity = 0
        $isNumber = [int]::TryParse($quantityText, [System.Globalization.NumberStyles]::Integer,
            [System.Globalization.CultureInfo]::InvariantCulture, [ref]$quantity)
        if (-not $quantityText) {
            $problems.Add("Regel ${lineNumber}: het aantal is niet ingevuld.")
        }
        elseif (-not $isNumber) {
            $problems.Add("Regel ${lineNumber}: het aantal '$quantityText' is geen geheel getal.")
        }
        elseif ($quantity -lt 1 -or $quantity -gt 100000) {
            $problems.Add("Regel ${lineNumber}: het aantal moet tussen 1 en 100000 liggen (nu $quantity).")
        }
        elseif ($itemName) {
            $lines.Add([pscustomobject]@{
                    PSTypeName = 'ScoutAutomation.RequestLine'
                    Branch     = $branch
                    ItemName   = $itemName
                    Quantity   = $quantity
                    LineNumber = $lineNumber
                })
        }
    }

    if ($problems.Count -gt 0) {
        return [pscustomobject]@{ Request = $null; Problems = $problems }
    }

    [pscustomobject]@{
        Request  = [pscustomobject]@{
            PSTypeName   = 'ScoutAutomation.Request'
            Branch       = $branch
            BranchSource = $branchSource
            Activity     = $activity
            FileName     = [System.IO.Path]::GetFileName($Path)
            SourcePath   = $Path
            Lines        = $lines.ToArray()
            ItemCount    = $lines.Count
            # Laatst bewaard: bepaalt welke aanvraag van een tak de nieuwste is (Merge-ScoutRequest).
            SubmittedAt  = [System.IO.File]::GetLastWriteTime($Path)
            ImportedAt   = Get-Date
        }
        Problems = $problems
    }
}
