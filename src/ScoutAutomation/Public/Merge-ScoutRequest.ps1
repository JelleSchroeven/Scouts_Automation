function Merge-ScoutRequest {
    <#
    .SYNOPSIS
        Combines the branches' requests using the highest-request rule.
    .DESCRIPTION
        Material is shared between the branches, so this function does not add requests
        together: for each item the highest requested quantity applies. If the Wouters ask
        for 6 shields and the Jonggivers for 4, the combined need is 6 shields.

        The highest-request rule applies per activity. Every activity starts from zero: an
        item only counts for an activity if a branch requests it for that activity. Requests
        without an activity form a group of their own (Activity is then empty).

        One result is returned per activity and item. HighestRequestBy names the branch that
        asked for the highest quantity. If several branches ask for the same highest quantity,
        all of them are listed in HighestRequestBy (alphabetically) and a warning is written:
        if those branches use the material at the same time, it is wise to bring more.

        The function only reads the requests it receives. It changes no data and moves no
        files. Empty input (an empty inbox) returns no result and no error.
    .PARAMETER Request
        The requests to combine (ScoutAutomation.Request), as returned by Import-ScoutRequest.
        The output of Receive-ScoutRequest can also be piped in directly: its Request
        property is used, and rejected files (which have no request) are skipped.
    .EXAMPLE
        Import-ScoutRequest | Merge-ScoutRequest

        Reads all requests from the inbox and shows the combined need per activity and item.
    .EXAMPLE
        Receive-ScoutRequest | Merge-ScoutRequest | Format-Table Activity, ItemName, Quantity, HighestRequestBy

        Processes the inbox and immediately combines the valid requests.
    .EXAMPLE
        $need = Merge-ScoutRequest -Request $requests -WarningVariable ties

        Combines previously imported requests and keeps the warnings about equal quantities.
    .INPUTS
        ScoutAutomation.Request or ScoutAutomation.InboxResult.
    .OUTPUTS
        ScoutAutomation.MergedRequestLine: Activity, ItemName, Quantity (the highest
        requested quantity) and HighestRequestBy (the branch or branches that asked for it).
    .LINK
        Import-ScoutRequest
    .LINK
        Receive-ScoutRequest
    #>
    [CmdletBinding()]
    [OutputType('ScoutAutomation.MergedRequestLine')]
    param(
        # ValueFromPipelineByPropertyName: an InboxResult from Receive-ScoutRequest binds
        # through its Request property. AllowNull: a rejected file has Request = $null.
        # AllowEmptyCollection: -Request @() (empty inbox) is not an error.
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [AllowNull()]
        [AllowEmptyCollection()]
        [PSTypeName('ScoutAutomation.Request')]
        [object[]]
        $Request
    )

    begin {
        # One entry per activity + item, keyed as "<activity>|<item>", e.g. 'Zomerkamp 2027|Schild'.
        # A PowerShell hashtable ignores case in its keys, so 'schild' and 'Schild' meet.
        # Each value is one entry that the loop in process creates and updates:
        #   Activity = 'Zomerkamp 2027'
        #   ItemName = 'Schild'
        #   Quantity = 6                     # highest quantity seen so far
        #   Branches = List[string] Wouters  # branch(es) that asked for that quantity
        $merged = @{}
    }

    process {
        # From the pipeline one request arrives at a time, with -Request a whole list.
        # foreach handles both, and skips $null (a rejected file) on its own.
        foreach ($singleRequest in $Request) {
            # The activity belongs to the whole request (one file = one activity), not to a line.
            $activity = $singleRequest.Activity

            foreach ($line in $singleRequest.Lines) {
                $key = "$activity|$($line.ItemName)"
                $current = $merged[$key]

                # First time this activity + item is seen: store it as the current highest request.
                if (-not $merged.ContainsKey($key)) {
                    $branches = [System.Collections.Generic.List[string]]::new()
                    $branches.Add($line.Branch)
                    $merged[$key] = [pscustomobject]@{
                        Activity = $activity
                        ItemName = $line.ItemName
                        Quantity = $line.Quantity
                        Branches = $branches
                    }
                    continue
                }
                # compare $line.Quantity with $merged[$key].Quantity:
                # higher -> new highest request: set Quantity, Clear() the branches, Add() this branch
                if ($line.Quantity -gt $current.Quantity) {
                    $current.Quantity = $line.Quantity
                    $current.Branches.Clear()
                    $current.Branches.Add($line.Branch)
                }

                # equal  -> tie: Add() this branch (only if it is not in the list yet)
                elseif ($line.Quantity -eq $current.Quantity) {
                    if (-not $current.Branches.Contains($line.Branch)) {
                        $current.Branches.Add($line.Branch)
                    }
                }
            }
        }
    }

    end {
        # Only now has every request been seen, so each entry holds its final highest request.
        # Sorted by activity and item, so the output never depends on the order of the files.
        foreach ($entry in ($merged.Values | Sort-Object -Property Activity, ItemName)) {
            # Sorted too: a tie lists the same branches in the same order on every run.
            $highestRequestBy = @($entry.Branches | Sort-Object)

            # More than one branch left at the end means a real tie between different branches
            # (the same branch twice was never added, a higher quantity cleared the list).
            if ($highestRequestBy.Count -gt 1) {
                $activityText = $entry.Activity
                if (-not $activityText) {
                    $activityText = '(no activity)'
                }
                Write-Warning "Tie for the highest quantity of '$($entry.ItemName)' in activity '$activityText': $($highestRequestBy -join ', ') each ask for $($entry.Quantity). Consider bringing more."
            }

            [pscustomobject]@{
                PSTypeName       = 'ScoutAutomation.MergedRequestLine'
                Activity         = $entry.Activity
                ItemName         = $entry.ItemName
                Quantity         = $entry.Quantity
                HighestRequestBy = $highestRequestBy
            }
        }
    }
}
