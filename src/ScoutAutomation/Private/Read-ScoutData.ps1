function Read-ScoutData {
    <#
    .SYNOPSIS
        Reads all records of a data type from its JSON file.
    .DESCRIPTION
        Returns an object with:
          Items   : editable list of typed objects
          Version : hash of the file at the moment of reading
        The version is passed back to Save-ScoutData to check that nobody else changed
        the file in the meantime.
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
                -Message "The data file '$path' does not exist. Run Initialize-ScoutDataStore first.")
    }

    Write-Verbose "Reading data from '$path'."
    $version = Get-ScoutFileVersion -Path $path
    $text = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)

    $items = [System.Collections.Generic.List[object]]::new()
    if (-not [string]::IsNullOrWhiteSpace($text)) {
        try {
            $parsed = ConvertFrom-Json -InputObject $text -ErrorAction Stop
        }
        catch {
            throw (New-ScoutErrorRecord -ErrorId 'DataFileInvalid' -Category InvalidData -TargetObject $path -Exception $_.Exception `
                    -Message "The data file '$path' does not contain valid JSON: $($_.Exception.Message)")
        }

        # foreach instead of the pipeline: Windows PowerShell 5.1 passes a JSON array on as
        # one object, foreach walks through the elements correctly in both versions.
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
