function Save-ScoutData {
    <#
    .SYNOPSIS
        Safely writes all records of a data type to its JSON file.
    .DESCRIPTION
        Three protections against data loss:
          1. Lock    : only one process at a time may write (Lock-ScoutDataFile).
          2. Version : if the file changed since Read-ScoutData, NOTHING is written
                        (otherwise someone else's changes would be lost).
          3. Atomic  : first write to a temporary file and then replace the original in one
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
        $ExpectedVersion
    )

    $path = Get-ScoutDataFilePath -Entity $Entity
    $lock = Lock-ScoutDataFile -Path $path -TimeoutSeconds $script:ScoutConfig.Storage.LockTimeoutSeconds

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
        # Always release the lock, even if something went wrong.
        $lock.Dispose()
    }
}
