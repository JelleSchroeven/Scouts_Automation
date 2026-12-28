function Backup-ScoutDataFile {
    <#
    .SYNOPSIS
        Copies a data file to the backup folder and removes the oldest backups.
    .DESCRIPTION
        Save-ScoutData calls this function while it holds the lock, just before the new
        version replaces the file. The copy gets a timestamp in its name, for example
        backups/stock_20261228-104500.json. For more writes in the same second a counter is
        added: stock_20261228-104500_1.json, _2, and so on. The counter is always the highest
        one of that second plus one, so a name that the cleanup freed is never reused.

        Afterwards only the newest backups of this file are kept: as many as
        Storage.BackupRetentionCount in the configuration. The names sort by time, so the
        oldest are found by name. LastWriteTime is no use here: File.Copy keeps the date of
        the original file.

        Only files that match the naming pattern are removed, so a file someone put in the
        folder by hand (stock_before-camp.json) is never deleted.

        Without Paths.Backups in the configuration nothing is backed up. If the file does not
        exist yet (first write), there is nothing to back up either.

        Like Save-ScoutData, this function uses .NET methods instead of cmdlets, so it does
        not inherit -WhatIf or -Confirm from the caller.
    .PARAMETER Path
        Full path of the data file to back up.
    .OUTPUTS
        System.String. The path of the new backup, or nothing if no backup was made.
    .EXAMPLE
        Backup-ScoutDataFile -Path 'C:\scouts\data\stock.json'

        Copies stock.json to the backup folder and keeps only the newest backups.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]
        $Path
    )

    $backupFolder = Get-ScoutPropertyValue -InputObject $script:ScoutConfig.Paths -Name 'Backups'
    if ([string]::IsNullOrWhiteSpace($backupFolder)) {
        Write-Verbose "No Paths.Backups in the configuration: no backup of '$Path'."
        return
    }
    if (-not [System.IO.File]::Exists($Path)) {
        Write-Verbose "'$Path' does not exist yet: nothing to back up."
        return
    }

    $baseName = [System.IO.Path]::GetFileNameWithoutExtension($Path)
    $extension = [System.IO.Path]::GetExtension($Path)
    $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss', [System.Globalization.CultureInfo]::InvariantCulture)

    try {
        $null = [System.IO.Directory]::CreateDirectory($backupFolder)

        # The highest number used in this second plus one, never the first free name. The
        # cleanup may already have removed the first backups of this second; reusing a freed
        # name would make the newest backup look like the oldest one.
        $samePattern = '^' + [regex]::Escape("${baseName}_$stamp") + '(_(?<counter>\d+))?' + [regex]::Escape($extension) + '$'
        $highest = -1
        foreach ($file in [System.IO.Directory]::GetFiles($backupFolder)) {
            $match = [regex]::Match([System.IO.Path]::GetFileName($file), $samePattern)
            if ($match.Success) {
                $number = 0
                if ($match.Groups['counter'].Success) { $number = [int]$match.Groups['counter'].Value }
                if ($number -gt $highest) { $highest = $number }
            }
        }

        if ($highest -lt 0) {
            $backupPath = [System.IO.Path]::Combine($backupFolder, "${baseName}_$stamp$extension")
        }
        else {
            $backupPath = [System.IO.Path]::Combine($backupFolder, "${baseName}_${stamp}_$($highest + 1)$extension")
        }
        # Copy without overwrite: if the name is taken anyway, this fails instead of
        # replacing an existing backup.
        [System.IO.File]::Copy($Path, $backupPath, $false)
    }
    catch {
        throw (New-ScoutErrorRecord -ErrorId 'BackupFailed' -Category WriteError -TargetObject $Path -Exception $_.Exception `
                -Message "Could not back up '$Path' to '$backupFolder': $($_.Exception.Message) Nothing was saved.")
    }
    Write-Verbose "Backup of '$Path' saved as '$backupPath'."

    # Cleaning up is not critical: if it fails, the new data is still saved.
    try {
        $keep = $script:ScoutConfig.Storage.BackupRetentionCount
        $pattern = '^' + [regex]::Escape($baseName) + '_(?<stamp>\d{8}-\d{6})(_(?<counter>\d+))?' + [regex]::Escape($extension) + '$'
        $backups = foreach ($file in [System.IO.Directory]::GetFiles($backupFolder)) {
            $match = [regex]::Match([System.IO.Path]::GetFileName($file), $pattern)
            if ($match.Success) {
                $counter = 0
                if ($match.Groups['counter'].Success) { $counter = [int]$match.Groups['counter'].Value }
                [pscustomobject]@{ Path = $file; Stamp = $match.Groups['stamp'].Value; Counter = $counter }
            }
        }

        # Newest first: by timestamp, then by counter within the same second.
        $oldBackups = @($backups | Sort-Object -Property Stamp, Counter -Descending | Select-Object -Skip $keep)
        foreach ($oldBackup in $oldBackups) {
            [System.IO.File]::Delete($oldBackup.Path)
            Write-Verbose "Old backup '$($oldBackup.Path)' removed."
        }
    }
    catch {
        Write-Warning "Old backups in '$backupFolder' could not be cleaned up: $($_.Exception.Message)"
    }

    $backupPath
}
