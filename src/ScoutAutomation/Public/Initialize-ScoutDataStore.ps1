function Initialize-ScoutDataStore {
    <#
    .SYNOPSIS
        Creates the data folder and empty data files if they do not exist yet.
    .DESCRIPTION
        Prepares the storage for a new installation: the data folder from the configuration
        and an empty JSON file for branches, catalogue, stock and activities.
        If Paths.Inbox, Paths.Archive (processed requests) and Paths.Rejected (quarantine)
        are in the configuration, those folders are created too. In production they are on
        the shared SMB folder.
        Existing files are never overwritten, so it is safe to run the command more
        than once.
    .EXAMPLE
        Initialize-ScoutDataStore -WhatIf

        Shows which folders and files would be created, without doing anything.
    .EXAMPLE
        Initialize-ScoutDataStore -Verbose

        Creates missing folders and files and shows what happens.
    .LINK
        Import-ScoutConfiguration
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType([void])]
    param()

    try {
        $config = Get-ScoutConfiguration
    }
    catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }

    $dataPath = $config.Paths.Data
    if (-not (Test-Path -LiteralPath $dataPath -PathType Container)) {
        if ($PSCmdlet.ShouldProcess($dataPath, 'Create data folder')) {
            try {
                # -WhatIf/-Confirm already handled by ShouldProcess above.
                $null = New-Item -Path $dataPath -ItemType Directory -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
            }
            catch {
                $PSCmdlet.ThrowTerminatingError((New-ScoutErrorRecord -ErrorId 'DataFolderCreateFailed' -Category WriteError `
                            -TargetObject $dataPath -Exception $_.Exception -Message "Cannot create the data folder '$dataPath': $($_.Exception.Message)"))
            }
        }
    }

    foreach ($entity in $script:ScoutEntity.Keys) {
        $filePath = Join-Path -Path $dataPath -ChildPath $script:ScoutEntity[$entity].FileName
        if (Test-Path -LiteralPath $filePath -PathType Leaf) {
            Write-Verbose "'$filePath' already exists, nothing changed."
            continue
        }
        if ($PSCmdlet.ShouldProcess($filePath, 'Create empty data file')) {
            try {
                [System.IO.File]::WriteAllText($filePath, '[]', [System.Text.UTF8Encoding]::new($false))
                Write-Verbose "'$filePath' created."
            }
            catch {
                $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'DataFileCreateFailed' -Category WriteError `
                            -TargetObject $filePath -Exception $_.Exception -Message "Cannot create '$filePath': $($_.Exception.Message)"))
            }
        }
    }

    # Folders for the requests: inbox, processed (Archive) and quarantine (Rejected).
    foreach ($folderKey in 'Inbox', 'Archive', 'Rejected') {
        $folderPath = Get-ScoutPropertyValue -InputObject $config.Paths -Name $folderKey
        if (-not $folderPath -or (Test-Path -LiteralPath $folderPath -PathType Container)) {
            continue
        }
        if ($PSCmdlet.ShouldProcess($folderPath, "Create folder ($folderKey)")) {
            try {
                $null = New-Item -Path $folderPath -ItemType Directory -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
                Write-Verbose "'$folderPath' created."
            }
            catch {
                $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'FolderCreateFailed' -Category WriteError `
                            -TargetObject $folderPath -Exception $_.Exception -Message "Cannot create the folder '$folderPath': $($_.Exception.Message)"))
            }
        }
    }
}
