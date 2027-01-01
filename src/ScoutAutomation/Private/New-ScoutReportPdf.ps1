function New-ScoutReportPdf {
    <#
    .SYNOPSIS
        Writes one table with a title to a PDF file (A4).
    .DESCRIPTION
        Knows nothing about the content, so every report can use it: the caller passes the
        title, the columns and the rows. The header row is repeated on every page, and every
        page ends with the footer text and the page number.

        The PDF is first created in a temporary folder and then copied to its place. If
        something goes wrong, the old report is not damaged. The temporary folder is always
        removed.

        The caller has to import the module PSWriteOffice first, as Export-ScoutReport does.
    .PARAMETER Column
        The columns in the right order: the name of the property and its relative width.
        Use [ordered]@{ }: a normal hashtable does not keep the order.
    .EXAMPLE
        New-ScoutReportPdf -Path $path -Title 'Lijst' -Footer 'Kamp' -Row $rows -Column ([ordered]@{ Artikel = 4; Aantal = 1 })
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'Export-ScoutReport asks ShouldProcess before it calls this function.')]
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory)]
        [string]
        $Path,

        [Parameter(Mandatory)]
        [string]
        $Title,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary]
        $Column,

        [Parameter(Mandatory)]
        [object[]]
        $Row,

        [Parameter(Mandatory)]
        [string]
        $Footer
    )

    $tempFolder = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath "ScoutAutomation-$([guid]::NewGuid())"
    $tempPath = Join-Path -Path $tempFolder -ChildPath 'report.pdf'
    $footerText = "$Footer - pagina "
    $heading = @{ Text = $Title; Level = 1 }
    $table = @{
        InputObject          = $Row
        Property             = [string[]]@($Column.Keys)
        ColumnWeight         = [double[]]@($Column.Values)
        RepeatHeaderRowCount = 1
        BorderWidth          = 0.5
        BorderColor          = '#808080'
    }

    try {
        $null = [System.IO.Directory]::CreateDirectory($tempFolder)

        # -Confirm:$false: Export-ScoutReport has already asked.
        $null = New-OfficePdf -Path $tempPath -Confirm:$false -ErrorAction Stop -Content {
            # Without this the pages are US Letter.
            Set-OfficePdfPageSetup -PageSize A4 -Margin 2cm
            Set-OfficePdfFooter {
                Add-OfficePdfText -Text $footerText
                Add-OfficePdfPageNumber -IncludeTotal
            }
            Add-OfficePdfHeading @heading
            Add-OfficePdfTable @table
        }

        if (-not [System.IO.File]::Exists($tempPath)) {
            throw "PSWriteOffice did not create the PDF '$tempPath'."
        }
        # $true = overwrite. Fails if the old report is open in a program that locks it.
        [System.IO.File]::Copy($tempPath, $Path, $true)
    }
    finally {
        if ([System.IO.Directory]::Exists($tempFolder)) {
            [System.IO.Directory]::Delete($tempFolder, $true)
        }
    }
}
