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

        The reports are in Dutch, because the leaders read them. Requests without an activity
        get 'checklist (zonder activiteit).csv'. Characters that are not allowed in a file name
        are replaced by a code: 'Kamp A/B' becomes 'Kamp A%2FB'.

        Copy or print a checklist before ticking items: a next run overwrites it.

        If a report cannot be written, for example because it is open in Excel, it gets an
        error (ReportWriteFailed). The other reports are written first, also with
        -ErrorAction Stop.

        The function only reads the requests: it changes no stock, catalogue or activities.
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
        ScoutAutomation.Report, one for each written file: Activity, Report (Checklist) and Path.
    .LINK
        Merge-ScoutRequest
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
        # Step 1: build the text of every report in memory.
        $reports = [System.Collections.Generic.List[object]]::new()
        foreach ($group in ($needs | Group-Object -Property Activity)) {
            # Without an activity the name of the group is empty.
            $activity = $group.Name
            $reports.Add([pscustomobject]@{
                    Activity = $activity
                    Report   = 'Checklist'
                    FileName = Get-ScoutReportFileName -Report 'checklist' -Activity $activity -Extension 'csv'
                    Text     = ConvertTo-ScoutChecklist -Need $group.Group
                })
        }

        # Step 2: write the files. Errors are kept until step 3, because with
        # -ErrorAction Stop the first WriteError would stop the other reports.
        $problems = [System.Collections.Generic.List[System.Management.Automation.ErrorRecord]]::new()
        foreach ($report in $reports) {
            $path = Join-Path -Path $reportFolder -ChildPath $report.FileName
            if (-not $PSCmdlet.ShouldProcess($path, 'Write report')) {
                continue
            }

            # .NET instead of Set-Content: a name with [ or ] is not seen as a wildcard, and
            # the encoding is the same in PowerShell 5.1 and 7.
            try {
                # Does nothing if the folder already exists.
                $null = [System.IO.Directory]::CreateDirectory($reportFolder)
                # UTF-8 with BOM, so Excel shows accents correctly.
                [System.IO.File]::WriteAllText($path, $report.Text, [System.Text.UTF8Encoding]::new($true))
            }
            catch {
                $problems.Add((New-ScoutErrorRecord -ErrorId 'ReportWriteFailed' -Category WriteError -TargetObject $path -Exception $_.Exception `
                            -Message "The report '$($report.FileName)' was not written. If it is open in Excel, close it and run again. Details: $($_.Exception.GetBaseException().Message)"))
                continue
            }

            [pscustomobject]@{
                PSTypeName = 'ScoutAutomation.Report'
                Activity   = $report.Activity
                Report     = $report.Report
                Path       = $path
            }
        }

        # Step 3: everything that could be written is written, now report the errors.
        foreach ($problem in $problems) {
            $PSCmdlet.WriteError($problem)
        }
    }
}
