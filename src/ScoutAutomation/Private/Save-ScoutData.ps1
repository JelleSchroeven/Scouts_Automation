function Save-ScoutData {
    <#
    .SYNOPSIS
        Safely writes all records of a data type to its JSON file.
    .DESCRIPTION
        Four protections against data loss:
          1. Lock    : only one process at a time may write (Lock-ScoutDataFile).
          2. Version : if the file changed since Read-ScoutData, NOTHING is written
                        (otherwise someone else's changes would be lost).
          3. Backup  : for the stock, the current file is copied to Paths.Backups first
                        (Backup-ScoutDataFile), so a wrong change can always be undone.
                        The lock prevents two writers at once, not wrong data.
          4. Atomic  : first write to a temporary file and then replace the original in one
                        step, so a crash never leaves a half-written file behind.
        This function deliberately uses .NET methods instead of cmdlets such as Move-Item:
        those would inherit -WhatIf and -Confirm from the caller and ask questions again.
        The public function decides through ShouldProcess WHETHER anything is saved.
    .OUTPUTS
        The new version (hash) of the file.
    .EXAMPLE
        $data = Read-ScoutData -Entity Item
        $data.Items.Add($newItem)
        Save-ScoutData -Entity Item -Items $data.Items -ExpectedVersion $data.Version
    .EXAMPLE
        $lock = Lock-ScoutDataFile -Path (Get-ScoutDataFilePath -Entity Stock)
        try {
            $data = Read-ScoutData -Entity Stock
            # ... change $data.Items ...
            Save-ScoutData -Entity Stock -Items $data.Items -ExpectedVersion $data.Version -Lock $lock
        }
        finally { $lock.Dispose() }

        Keeps the stock locked from reading to saving, so nobody else can edit it in between.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Branch', 'Item', 'Stock', 'Activity')]
        [string]
        $Entity,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]
        $Items,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]
        $ExpectedVersion,

        # A lock the caller already holds (Lock-ScoutDataFile), for example because it keeps the
        # stock locked from reading to saving. Then this function does not take its own lock
        # (that would fail: FileShare None) and leaves releasing it to the caller.
        [Parameter()]
        [System.IO.FileStream]
        $Lock
    )

    $path = Get-ScoutDataFilePath -Entity $Entity
    $ownLock = $null -eq $Lock
    if ($ownLock) {
        $Lock = Lock-ScoutDataFile -Path $path -TimeoutSeconds $script:ScoutConfig.Storage.LockTimeoutSeconds
    }
    elseif ($Lock.Name -ne [System.IO.Path]::GetFullPath("$path.lock")) {
        throw "The lock '$($Lock.Name)' does not belong to '$path'."
    }

    try {
        $currentVersion = Get-ScoutFileVersion -Path $path
        if ($currentVersion -ne $ExpectedVersion) {
            throw (New-ScoutErrorRecord -ErrorId 'DataFileChanged' -Category WriteError -TargetObject $path `
                    -Message "The data file '$path' was changed by someone else in the meantime. Nothing was saved, run the command again.")
        }

        $records = @($Items | ConvertTo-ScoutRecord -Entity $Entity)
        $json = ConvertTo-Json -InputObject $records -Depth 5

        $tempPath = "$path.tmp"
        [System.IO.File]::WriteAllText($tempPath, $json, [System.Text.UTF8Encoding]::new($false))

        if ($Entity -eq 'Stock') {
            # Under the lock and just before the replace: the backup is exactly the version that
            # is about to be overwritten. If the backup fails, nothing is saved.
            try {
                $null = Backup-ScoutDataFile -Path $path
            }
            catch {
                [System.IO.File]::Delete($tempPath)
                throw
            }
        }

        if (Test-Path -LiteralPath $path -PathType Leaf) {
            # [NullString]::Value instead of $null: PowerShell converts $null to an empty string
            # for a .NET parameter of type string, and Replace refuses "".
            [System.IO.File]::Replace($tempPath, $path, [NullString]::Value)
        }
        else {
            [System.IO.File]::Move($tempPath, $path)
        }

        Write-Verbose "$($Items.Count) record(s) saved in '$path'."
        Get-ScoutFileVersion -Path $path
    }
    finally {
        # Always release our own lock, even if something went wrong. A lock from the caller is
        # released by the caller.
        if ($ownLock) {
            $Lock.Dispose()
        }
    }
}
