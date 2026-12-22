function Import-ScoutRequest {
    <#
    .SYNOPSIS
        Reads the branches' material requests from the inbox (CSV).
    .DESCRIPTION
        Each branch puts one CSV file with its material list in the inbox. This function reads
        those files, checks them and returns one request per valid file.

        Expected format (delimiter ';' or ',', as Excel saves it):

            Tak;Artikel;Aantal;Activiteit
            Wouters;Schild;6;Zomerkamp 2027
            Wouters;Tent 6p;4;Zomerkamp 2027

        The columns Tak and Activiteit are optional. Without a column Tak the branch is taken
        from the file name: 'Wouters.csv' or 'wouters_zomerkamp.csv' is a request from the
        Wouters. English column names (Branch, Item, Quantity, Activity) are allowed too.

        Checks per file: required columns, one existing branch per file, every item exists in
        the catalogue and is listed only once, every quantity is a whole number from 1 to
        100000, and if an activity is given, it exists and the branch takes part in it.

        An invalid file gives a non-terminating error (error code RequestInvalid) with all
        problems and their line numbers, the other files are simply processed. The error has
        the path of the file as its TargetObject, so a next step can move it to the folder
        rejected/.

        This function only reads: it moves and changes no files. To process the inbox (good
        files to the archive, bad ones to quarantine), use
        Receive-ScoutRequest.
    .PARAMETER Path
        A CSV file or a folder with CSV files. Defaults to the inbox from the configuration
        (Paths.Inbox).
    .EXAMPLE
        Import-ScoutRequest

        Reads all requests from the inbox in the configuration.
    .EXAMPLE
        Import-ScoutRequest -Path .\examples\aanvragen\wouters.csv | Select-Object -ExpandProperty Lines

        Reads one file and shows the requested items.
    .EXAMPLE
        Import-ScoutRequest -ErrorVariable requestErrors -ErrorAction SilentlyContinue
        $requestErrors | ForEach-Object { "$($_.TargetObject): $($_.Exception.Message)" }

        Reads all valid requests and then shows which files were rejected and why.
    .INPUTS
        System.String or FileInfo (for example from Get-ChildItem).
    .OUTPUTS
        ScoutAutomation.Request, with the properties Branch, Activity, FileName, SourcePath,
        BranchSource (Column or FileName), Lines (ScoutAutomation.RequestLine: Branch, ItemName, Quantity, LineNumber),
        ItemCount, SubmittedAt (when the file was last saved) and ImportedAt.
    .LINK
        Receive-ScoutRequest
    .LINK
        Get-ScoutItem
    .LINK
        Get-ScoutBranch
    #>
    [CmdletBinding()]
    [OutputType('ScoutAutomation.Request')]
    param(
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('FullName')]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $Path
    )

    begin {
        try {
            $branches = (Read-ScoutData -Entity Branch).Items
            $catalog = (Read-ScoutData -Entity Item).Items
            $activities = (Read-ScoutData -Entity Activity).Items
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
    }

    process {
        if (-not $Path) {
            $inbox = Get-ScoutPropertyValue -InputObject $script:ScoutConfig.Paths -Name 'Inbox'
            if (-not $inbox) {
                $PSCmdlet.ThrowTerminatingError((New-ScoutErrorRecord -ErrorId 'InboxNotConfigured' -Category InvalidArgument `
                            -Message 'No inbox is configured. Add Paths.Inbox to the configuration or use -Path.'))
            }
            $Path = $inbox
        }

        foreach ($entry in $Path) {
            if (-not (Test-Path -LiteralPath $entry)) {
                $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'RequestPathNotFound' -Category ObjectNotFound -TargetObject $entry `
                            -Message "The path '$entry' does not exist. Check that the shared folder is reachable."))
                continue
            }

            if (Test-Path -LiteralPath $entry -PathType Container) {
                $files = @(Get-ChildItem -LiteralPath $entry -Filter '*.csv' -File | Sort-Object -Property Name)
                if ($files.Count -eq 0) {
                    Write-Verbose "No requests found in '$entry'."
                }
            }
            else {
                $files = @(Get-Item -LiteralPath $entry)
            }

            foreach ($file in $files) {
                Write-Verbose "Reading request: '$($file.FullName)'."
                try {
                    $csv = Read-ScoutCsvFile -Path $file.FullName
                }
                catch {
                    $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'RequestUnreadable' -Category ReadError `
                                -TargetObject $file.FullName -Exception $_.Exception `
                                -Message "The file '$($file.Name)' could not be read: $($_.Exception.Message)"))
                    continue
                }

                $result = ConvertTo-ScoutRequest -Csv $csv -Path $file.FullName `
                    -KnownBranch $branches -KnownItem $catalog -KnownActivity $activities

                if ($result.Problems.Count -gt 0) {
                    $message = "The request '$($file.Name)' is invalid:`n - " + ($result.Problems -join "`n - ")
                    $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'RequestInvalid' -Category InvalidData `
                                -TargetObject $file.FullName -Message $message))
                    continue
                }

                Write-Verbose "Request from '$($result.Request.Branch)' read: $($result.Request.ItemCount) item(s)."
                $result.Request
            }
        }
    }
}
