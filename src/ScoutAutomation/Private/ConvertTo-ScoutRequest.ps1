function ConvertTo-ScoutRequest {
    <#
    .SYNOPSIS
        Checks the rows of one request file and converts them to a request.
    .DESCRIPTION
        A request file is the material list of one branch. This function checks:
          - the required columns Artikel and Aantal (English names are allowed too),
          - that there is at least one row,
          - the branch: from the column Tak, or from the file name if that column is missing
            (wouters.csv, Wouters_zomerkamp.csv, ...). All rows must be about the same,
            existing branch,
          - that every item is in the catalogue and appears only once,
          - that every quantity is a whole number greater than 0,
          - if there is a column Activiteit: that the activity exists and the branch takes part.
        A column that appears twice in the header is reported too.
        All problems are collected instead of stopping at the first one, so the leader sees
        everything that has to be changed at once.

        Names are compared case-insensitively and kept in the spelling of the branch list,
        catalogue or activity list.
    .OUTPUTS
        An object with Request (the request, or $null) and Problems (list of error messages).
        BranchSource in the request tells whether the branch comes from the column (Column)
        or from the file name (FileName).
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
        $problems.Add("The column '$($Csv.DuplicateHeader)' appears more than once in the header.")
        return [pscustomobject]@{ Request = $null; Problems = $problems }
    }

    # Column names: Dutch as in the leaders' Excel files, English is allowed too. Case does not matter.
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
            $problems.Add("The column '$($columnAliases[$required][0])' is missing. Expected header: Tak;Artikel;Aantal (Tak and ;Activiteit are optional).")
        }
    }
    if ($problems.Count -gt 0) {
        return [pscustomobject]@{ Request = $null; Problems = $problems }
    }

    if ($Csv.Rows.Count -eq 0) {
        $problems.Add('The file contains no request lines, only a header or nothing at all.')
        return [pscustomobject]@{ Request = $null; Problems = $problems }
    }

    # Branch: from the column Tak, or otherwise from the file name. One file = one branch.
    $branch = $null
    $hasBranchColumn = $columns.ContainsKey('Branch')
    if ($hasBranchColumn) {
        $branchSource = 'Column'
        $branchNames = @($Csv.Rows | ForEach-Object { ([string]$_.($columns.Branch)).Trim() } | Where-Object { $_ } | Sort-Object -Unique)
    }
    else {
        # The file name is the branch ('wouters.csv') or starts with it, followed by
        # '-', '_', '.' or a space ('Wouters_zomerkamp.csv'). Longest name first, so that
        # for example 'Jonggivers' is not recognised as 'Jong'.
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
            $problems.Add("There is no column Tak and the file name '$([System.IO.Path]::GetFileName($Path))' does not start with a known branch. Add a column Tak or name the file after the branch, for example 'Wouters.csv'. Known branches: $(($KnownBranch | ForEach-Object Name) -join ', ').")
        }
    }

    if ($branchNames.Count -eq 0) {
        # Without a column Tak the problem was already reported above.
        if ($hasBranchColumn) {
            $problems.Add('No branch is filled in in the column Tak.')
        }
    }
    elseif ($branchNames.Count -gt 1) {
        $problems.Add("A request file can only be about one branch, but this file contains: $($branchNames -join ', '). Make a separate file for each branch.")
    }
    else {
        $index = Get-ScoutRecordIndex -List $KnownBranch -KeyProperty 'Name' -Key $branchNames[0]
        if ($index -lt 0) {
            $problems.Add("The branch '$($branchNames[0])' does not exist. Known branches: $(($KnownBranch | ForEach-Object Name) -join ', ').")
        }
        else {
            $branch = $KnownBranch[$index].Name
        }
    }

    # Activity (optional): one value for the whole file.
    $activity = ''
    if ($columns.ContainsKey('Activity')) {
        $activityNames = @($Csv.Rows | ForEach-Object { ([string]$_.($columns.Activity)).Trim() } | Where-Object { $_ } | Sort-Object -Unique)
        if ($activityNames.Count -gt 1) {
            $problems.Add("A request file can only be about one activity, but this file contains: $($activityNames -join ', ').")
        }
        elseif ($activityNames.Count -eq 1) {
            $index = Get-ScoutRecordIndex -List $KnownActivity -KeyProperty 'Name' -Key $activityNames[0]
            if ($index -lt 0) {
                $problems.Add("The activity '$($activityNames[0])' does not exist.")
            }
            else {
                $activity = $KnownActivity[$index].Name
                $participants = @($KnownActivity[$index].Branches)
                if ($branch -and -not ($participants -contains $branch)) {
                    $problems.Add("The branch '$branch' does not take part in '$activity' (participants: $($participants -join ', ')).")
                }
            }
        }
    }

    # Lines: item and quantity per row.
    $lines = [System.Collections.Generic.List[object]]::new()
    $seen = @{}
    foreach ($row in $Csv.Rows) {
        $lineNumber = $row.LineNumber
        $itemText = ([string]$row.($columns.Item)).Trim()
        $quantityText = ([string]$row.($columns.Quantity)).Trim()
        if ($hasBranchColumn -and -not ([string]$row.($columns.Branch)).Trim()) {
            $problems.Add("Line ${lineNumber}: the branch is not filled in.")
        }

        $itemName = $null
        if (-not $itemText) {
            $problems.Add("Line ${lineNumber}: the item is not filled in.")
        }
        else {
            $index = Get-ScoutRecordIndex -List $KnownItem -KeyProperty 'Name' -Key $itemText
            if ($index -lt 0) {
                $problems.Add("Line ${lineNumber}: the item '$itemText' is not in the catalogue.")
            }
            else {
                $itemName = $KnownItem[$index].Name
                if ($seen.ContainsKey($itemName)) {
                    $problems.Add("Line ${lineNumber}: the item '$itemName' is already on line $($seen[$itemName]). List every item only once.")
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
            $problems.Add("Line ${lineNumber}: the quantity is not filled in.")
        }
        elseif (-not $isNumber) {
            $problems.Add("Line ${lineNumber}: the quantity '$quantityText' is not a whole number.")
        }
        elseif ($quantity -lt 1 -or $quantity -gt 100000) {
            $problems.Add("Line ${lineNumber}: the quantity must be between 1 and 100000 (now $quantity).")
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
            # Last saved: decides which request of a branch is the newest (Merge-ScoutRequest).
            SubmittedAt  = [System.IO.File]::GetLastWriteTime($Path)
            ImportedAt   = Get-Date
        }
        Problems = $problems
    }
}
