function Export-ScoutReport {
    <#
    .SYNOPSIS
        Writes the reports of each activity for the leaders.
    .DESCRIPTION
        IMPORTANT: always pass ALL requests, not only the new ones. Every run overwrites the
        earlier reports of the same activity, so incomplete input replaces a correct report
        with an incomplete one. Receive-ScoutRequest only returns the requests that are in
        the inbox at that moment.

        Takes the output of Merge-ScoutRequest and writes to the folder Paths.Reports, which is
        created if it does not exist yet. For each activity:

            checklist_<activity>.csv   all material, with a box to tick, the quantity and
                                       the branches that need it
            boodschappenlijst_<activity>.pdf
                                       only the items that are short according to
                                       Test-ScoutStock, with an empty column to tick, or
                                       'Niets te kopen' if nothing is short

        The reports are in Dutch, because the leaders read them. Requests without an activity
        get 'checklist (zonder activiteit).csv' (the shopping list likewise). Characters that are not allowed in a file name
        are replaced by a code: 'Kamp A/B' becomes 'Kamp A%2FB'.

        Copy or print a checklist before ticking items: a next run overwrites it.

        The shopping list needs the module PSWriteOffice, version 4.1.0:

            Install-Module PSWriteOffice -RequiredVersion 4.1.0 -Scope CurrentUser

        Without that module (PdfModuleMissing), or if the stock cannot be read
        (StockCheckFailed), the checklists are still written, but no shopping list. An older
        shopping list then stays and may be outdated.

        Every activity is compared with the full stock. If two activities are short of the
        same item, it is on both shopping lists.

        If a report cannot be written, for example because it is open in Excel, it gets an
        error (ReportWriteFailed). The other reports are written first, also with
        -ErrorAction Stop.

        The function only reads the requests and the stock: it changes no stock, catalogue or activities.
        With -WhatIf nothing is written and no folder is created.
    .PARAMETER InputObject
        The combined need (ScoutAutomation.MergedRequestLine), as Merge-ScoutRequest returns it.
    .EXAMPLE
        Import-ScoutRequest | Merge-ScoutRequest | Export-ScoutReport

        Writes the reports for all requests in the inbox.
    .EXAMPLE
        Import-ScoutRequest | Merge-ScoutRequest | Export-ScoutReport -WhatIf

        Shows which reports would be written, without writing anything.
    .INPUTS
        ScoutAutomation.MergedRequestLine.
    .OUTPUTS
        ScoutAutomation.Report, one for each written file: Activity, Report (Checklist
        or ShoppingList) and Path.
    .LINK
        Merge-ScoutRequest
    .LINK
        Test-ScoutStock
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType('ScoutAutomation.Report')]
    param(
        # AllowEmptyCollection: -InputObject @() (nothing requested) is not an error.
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [AllowEmptyCollection()]
        [PSTypeName('ScoutAutomation.MergedRequestLine')]
        [object[]]
        $InputObject
    )

    begin {
        $reportFolder = $null
        if ($null -ne $script:ScoutConfig) {
            $reportFolder = Get-ScoutPropertyValue -InputObject $script:ScoutConfig.Paths -Name 'Reports'
        }
        if (-not $reportFolder) {
            $PSCmdlet.ThrowTerminatingError((New-ScoutErrorRecord -ErrorId 'FolderNotConfigured' -Category InvalidArgument `
                        -TargetObject 'Reports' -Message 'Paths.Reports is missing in the configuration. Configure the folder for the reports.'))
        }

        $needs = [System.Collections.Generic.List[object]]::new()
    }

    process {
        # Only collect here: a report needs all lines of its activity.
        foreach ($line in $InputObject) {
            $needs.Add($line)
        }
    }

    end {
        if ($needs.Count -eq 0) {
            return
        }

        # Errors are kept until step 4, because with -ErrorAction Stop the first WriteError
        # would stop the other reports.
        $problems = [System.Collections.Generic.List[System.Management.Automation.ErrorRecord]]::new()

        # Step 1: what do the shopping lists need? If something is missing, $canShop becomes
        # $false: then there is no shopping list, and certainly no 'Niets te kopen'.
        $canShop = $true
        $stockByActivity = @{}
        try {
            # One check for all activities, so every list starts from the same stock.
            foreach ($group in ($needs | Test-ScoutStock | Group-Object -Property Activity)) {
                $stockByActivity[$group.Name] = $group.Group
            }
        }
        catch {
            $canShop = $false
            $problems.Add((New-ScoutErrorRecord -ErrorId 'StockCheckFailed' -Category ReadError -TargetObject 'Stock' -Exception $_.Exception `
                        -Message "The shopping lists were not written, because the stock could not be checked. Older shopping lists may be outdated. Details: $($_.Exception.Message)"))
        }

        # Not in RequiredModules: the rest of ScoutAutomation has to work without it.
        $pdfVersion = '4.1.0'
        try {
            Import-Module -Name PSWriteOffice -RequiredVersion $pdfVersion -ErrorAction Stop
        }
        catch {
            $canShop = $false
            $problems.Add((New-ScoutErrorRecord -ErrorId 'PdfModuleMissing' -Category NotInstalled -TargetObject 'PSWriteOffice' -Exception $_.Exception `
                        -Message "The shopping lists were not written, because PSWriteOffice $pdfVersion could not be loaded. Older shopping lists may be outdated. Install it with: Install-Module PSWriteOffice -RequiredVersion $pdfVersion -Scope CurrentUser. Details: $($_.Exception.Message)"))
        }

        # Step 2: build the content of every report in memory.
        $reports = [System.Collections.Generic.List[object]]::new()
        foreach ($group in ($needs | Group-Object -Property Activity)) {
            # Without an activity the name of the group is empty.
            $activity = $group.Name
            $reports.Add([pscustomobject]@{
                    Activity = $activity
                    Report   = 'Checklist'
                    FileName = Get-ScoutReportFileName -Report 'checklist' -Activity $activity -Extension 'csv'
                    Content  = ConvertTo-ScoutChecklist -Need $group.Group
                })
            if ($canShop) {
                $reports.Add([pscustomobject]@{
                        Activity = $activity
                        Report   = 'ShoppingList'
                        FileName = Get-ScoutReportFileName -Report 'boodschappenlijst' -Activity $activity -Extension 'pdf'
                        Content  = @(ConvertTo-ScoutShoppingList -StockCheck $stockByActivity[$activity])
                    })
            }
        }

        # Step 3: write the files.
        foreach ($report in $reports) {
            $path = Join-Path -Path $reportFolder -ChildPath $report.FileName
            if (-not $PSCmdlet.ShouldProcess($path, 'Write report')) {
                continue
            }

            try {
                # Does nothing if the folder already exists.
                $null = [System.IO.Directory]::CreateDirectory($reportFolder)
                if ($report.Report -eq 'ShoppingList') {
                    $activityText = $report.Activity
                    if (-not $activityText) {
                        $activityText = '(zonder activiteit)'
                    }
                    # The numbers are relative widths.
                    $columns = [ordered]@{ 'Gekocht' = 1.2; 'Artikel' = 4.5; 'Nodig' = 1; 'In voorraad' = 1.6; 'Te kopen' = 1.2 }
                    New-ScoutReportPdf -Path $path -Title "Boodschappenlijst - $activityText" -Footer $activityText -Column $columns -Row $report.Content
                }
                else {
                    # .NET instead of Set-Content: a name with [ or ] is not seen as a wildcard,
                    # and the encoding is the same in PowerShell 5.1 and 7.
                    # UTF-8 with BOM, so Excel shows accents correctly.
                    [System.IO.File]::WriteAllText($path, $report.Content, [System.Text.UTF8Encoding]::new($true))
                }
            }
            catch {
                $problems.Add((New-ScoutErrorRecord -ErrorId 'ReportWriteFailed' -Category WriteError -TargetObject $path -Exception $_.Exception `
                            -Message "The report '$($report.FileName)' was not written. If it is open in another program, such as Excel or a PDF reader, close it and run again. Details: $($_.Exception.GetBaseException().Message)"))
                continue
            }

            [pscustomobject]@{
                PSTypeName = 'ScoutAutomation.Report'
                Activity   = $report.Activity
                Report     = $report.Report
                Path       = $path
            }
        }

        # Step 4: everything that could be written is written, now report the errors.
        foreach ($problem in $problems) {
            $PSCmdlet.WriteError($problem)
        }
    }
}
