function Lock-ScoutDataFile {
    <#
    .SYNOPSIS
        Takes an exclusive lock on a data file.
    .DESCRIPTION
        Opens '<file>.lock' without allowing sharing (FileShare None). As long as the stream
        is open, no other process (not even on another machine through a shared folder) can
        take the same lock. If the lock is taken, the function retries until the timeout from
        the configuration has passed.

        DeleteOnClose removes the lock file on Dispose(). If the process crashes, the
        operating system releases the handle, so no orphaned lock is left behind.

        The caller must ALWAYS release the returned stream with Dispose(), preferably in
        a finally block.
    .EXAMPLE
        $lock = Lock-ScoutDataFile -Path $path
        try { <edit the file> } finally { $lock.Dispose() }
    #>
    [CmdletBinding()]
    [OutputType([System.IO.FileStream])]
    param(
        [Parameter(Mandatory)]
        [string]
        $Path,

        [Parameter()]
        [ValidateRange(1, 300)]
        [int]
        $TimeoutSeconds = 10
    )

    $lockPath = "$Path.lock"
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)

    while ($true) {
        try {
            $stream = [System.IO.FileStream]::new(
                $lockPath,
                [System.IO.FileMode]::OpenOrCreate,
                [System.IO.FileAccess]::ReadWrite,
                [System.IO.FileShare]::None,
                1,
                [System.IO.FileOptions]::DeleteOnClose)
            Write-Verbose "Lock taken on '$lockPath'."
            return $stream
        }
        # DirectoryNotFoundException is also an IOException, so it has to come first:
        # a missing folder is not a busy lock, and waiting for the timeout would not help.
        catch [System.IO.DirectoryNotFoundException] {
            throw (New-ScoutErrorRecord -ErrorId 'DataFileNotFound' -Category ObjectNotFound -TargetObject $Path -Exception $_.Exception `
                    -Message "The folder of '$Path' does not exist. Run Initialize-ScoutDataStore first.")
        }
        catch [System.IO.IOException] {
            if ((Get-Date) -ge $deadline) {
                throw (New-ScoutErrorRecord -ErrorId 'DataFileLocked' -Category ResourceBusy -TargetObject $Path -Exception $_.Exception `
                        -Message "The data file '$Path' has been in use by another process for $TimeoutSeconds seconds. Try again later.")
            }
            Write-Verbose "Lock on '$lockPath' is taken, trying again."
            Start-Sleep -Milliseconds 200
        }
    }
}
