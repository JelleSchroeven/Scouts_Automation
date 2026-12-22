function Receive-ScoutRequest {
    <#
    .SYNOPSIS
        Processes the inbox: good requests go to the archive, bad ones to quarantine.
    .DESCRIPTION
        Takes all CSV files from the inbox (Paths.Inbox) and checks them like
        Import-ScoutRequest does. After that:
          - a valid request is moved to the folder with processed requests
            (Paths.Archive),
          - an invalid request is moved to quarantine (Paths.Rejected), together with a text
            file '<name>.reason.txt' that says exactly what is wrong, so the leader can fix it
            and put it back in the inbox.
        The moved files get the date and time of processing at the start of their name
        (20261221-093000_wouters.csv), so a new version from the same branch never
        overwrites an older one.

        A file that is still open (for example in Excel) stays in the inbox and is tried again
        at the next run. If the inbox is not reachable (shared folder offline), the function
        stops with an error instead of processing only
        half of it.

        With -WhatIf nothing is moved or created: you only see what would happen.

        One result is returned for every moved file, also for rejected files. The valid
        requests themselves are in the property Request.
    .EXAMPLE
        Receive-ScoutRequest -WhatIf

        Shows which requests would be processed and which would be put in quarantine.
    .EXAMPLE
        Receive-ScoutRequest | Format-Table FileName, Status, Branch, Reason

        Processes the inbox and shows per file whether it was processed or rejected, and why.
    .EXAMPLE
        $requests = Receive-ScoutRequest | Where-Object Status -eq 'Processed' | ForEach-Object Request

        Processes the inbox and keeps the valid requests for the next step (highest-request rule).
    .INPUTS
        None.
    .OUTPUTS
        ScoutAutomation.InboxResult: FileName, Status (Processed or Rejected), Branch,
        Destination (new location of the file), Reason (empty or the problems) and
        Request (the request, only when Processed).
    .LINK
        Import-ScoutRequest
    .LINK
        Initialize-ScoutDataStore
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType('ScoutAutomation.InboxResult')]
    param()

    # All three folders must be configured and exist.
    $folders = @{}
    foreach ($folderKey in 'Inbox', 'Archive', 'Rejected') {
        $folderPath = $null
        if ($null -ne $script:ScoutConfig) {
            $folderPath = Get-ScoutPropertyValue -InputObject $script:ScoutConfig.Paths -Name $folderKey
        }
        if (-not $folderPath) {
            $PSCmdlet.ThrowTerminatingError((New-ScoutErrorRecord -ErrorId 'FolderNotConfigured' -Category InvalidArgument `
                        -TargetObject $folderKey -Message "Paths.$folderKey is missing in the configuration. Configure the inbox, archive and quarantine."))
        }
        if (-not (Test-Path -LiteralPath $folderPath -PathType Container)) {
            $PSCmdlet.ThrowTerminatingError((New-ScoutErrorRecord -ErrorId 'FolderNotFound' -Category ObjectNotFound `
                        -TargetObject $folderPath `
                        -Message "The folder '$folderPath' (Paths.$folderKey) is not reachable. Check the connection to the shared folder or run Initialize-ScoutDataStore. Nothing was processed."))
        }
        $folders[$folderKey] = $folderPath
    }

    try {
        $branches = (Read-ScoutData -Entity Branch).Items
        $catalog = (Read-ScoutData -Entity Item).Items
        $activities = (Read-ScoutData -Entity Activity).Items
    }
    catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }

    $files = @(Get-ChildItem -LiteralPath $folders.Inbox -Filter '*.csv' -File | Sort-Object -Property Name)
    if ($files.Count -eq 0) {
        Write-Verbose "No requests in '$($folders.Inbox)'."
        return
    }

    # One timestamp for the whole run: everything that was processed together belongs together.
    $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss', [System.Globalization.CultureInfo]::InvariantCulture)

    foreach ($file in $files) {
        try {
            $csv = Read-ScoutCsvFile -Path $file.FullName
        }
        catch [System.IO.IOException] {
            Write-Warning "The request '$($file.Name)' is in use (is it still open in Excel?) and stays in the inbox until the next run."
            continue
        }

        $result = ConvertTo-ScoutRequest -Csv $csv -Path $file.FullName `
            -KnownBranch $branches -KnownItem $catalog -KnownActivity $activities
        $isValid = $result.Problems.Count -eq 0

        if ($isValid) {
            $targetFolder = $folders.Archive
            $action = "Process request from $($result.Request.Branch) and move it to '$targetFolder'"
        }
        else {
            $targetFolder = $folders.Rejected
            $action = "Put invalid request in quarantine in '$targetFolder' ($($result.Problems.Count) problem(s))"
        }

        if (-not $PSCmdlet.ShouldProcess($file.Name, $action)) {
            continue
        }

        # Unique target name: timestamp first, sequence number if that name already exists.
        $targetName = "${stamp}_$($file.Name)"
        $counter = 1
        while (Test-Path -LiteralPath (Join-Path -Path $targetFolder -ChildPath $targetName)) {
            $counter++
            $targetName = "${stamp}_${counter}_$($file.Name)"
        }
        $targetPath = Join-Path -Path $targetFolder -ChildPath $targetName

        # .NET instead of Move-Item: the decision was already made through ShouldProcess above.
        try {
            [System.IO.File]::Move($file.FullName, $targetPath)
        }
        catch {
            Write-Warning "The request '$($file.Name)' could not be moved and stays in the inbox: $($_.Exception.Message)"
            continue
        }

        $reason = ''
        if (-not $isValid) {
            $reason = $result.Problems -join [Environment]::NewLine
            $reasonLines = [System.Collections.Generic.List[string]]::new()
            $reasonLines.Add("Request: $($file.Name)")
            $reasonLines.Add("Rejected on: $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture))")
            $reasonLines.Add('')
            $reasonLines.Add('What has to be changed:')
            foreach ($problem in $result.Problems) {
                $reasonLines.Add(" - $problem")
            }
            $reasonLines.Add('')
            $reasonLines.Add('Fix the file and put it back in the inbox.')
            $reasonText = $reasonLines -join [Environment]::NewLine
            $reasonPath = "$targetPath.reason.txt"
            try {
                # UTF-8 with BOM, so Notepad and Windows PowerShell 5.1 show accents correctly.
                [System.IO.File]::WriteAllText($reasonPath, $reasonText, [System.Text.UTF8Encoding]::new($true))
            }
            catch {
                Write-Warning "The reason file '$reasonPath' could not be created: $($_.Exception.Message)"
            }
            Write-Warning "The request '$($file.Name)' is in quarantine: $($result.Problems -join ' | ')"
        }
        else {
            Write-Verbose "Request '$($file.Name)' from $($result.Request.Branch) processed, moved to '$targetPath'."
            $result.Request.SourcePath = $targetPath
        }

        $status = 'Rejected'
        $branch = ''
        if ($isValid) {
            $status = 'Processed'
            $branch = $result.Request.Branch
        }
        [pscustomobject]@{
            PSTypeName  = 'ScoutAutomation.InboxResult'
            FileName    = $file.Name
            Status      = $status
            Branch      = $branch
            Destination = $targetPath
            Reason      = $reason
            Request     = $result.Request
        }
    }
}
