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

        If a branch sends several requests for the same activity, its newest quantity per item
        counts (SubmittedAt, the time the file was last saved). If that quantity is lower than
        before, a warning asks whether the branch is sure. An item that is missing from the
        newer request keeps its earlier quantity.

        One result is returned per activity and item. HighestRequestBy names the branch that
        asked for the highest quantity. If several branches ask for the same highest quantity,
        all of them are listed in HighestRequestBy (alphabetically) and a warning is written:
        if those branches use the material at the same time, it is wise to bring more.
        RequestedBy lists every branch that asked for the item, whatever the quantity.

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
        $need = Merge-ScoutRequest -Request $requests -WarningVariable warnings

        Combines previously imported requests and keeps the warnings (ties and lowered quantities).
    .INPUTS
        ScoutAutomation.Request or ScoutAutomation.InboxResult.
    .OUTPUTS
        ScoutAutomation.MergedRequestLine: Activity, ItemName, Quantity (the highest
        requested quantity), HighestRequestBy (the branch or branches that asked for that
        quantity) and RequestedBy (all branches that asked for the item).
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
        # Every request is kept until end: only then is it known which one is the newest.
        $received = [System.Collections.Generic.List[object]]::new()
    }

    process {
        # From the pipeline one request arrives at a time, with -Request a whole list.
        # A rejected file arrives as $null and is skipped.
        foreach ($singleRequest in $Request) {
            if ($null -ne $singleRequest) {
                $received.Add($singleRequest)
            }
        }
    }

    end {
        # Step 1: the newest quantity per activity + item + branch.
        # Oldest file first, so a newer request overwrites an older one. FileName decides when
        # two files have the same time, so the result is the same on every run.
        # A PowerShell hashtable ignores case in its keys, so 'schild' and 'Schild' meet.
        $newest = @{}
        foreach ($singleRequest in ($received | Sort-Object -Property SubmittedAt, FileName)) {
            # The activity belongs to the whole request (one file = one activity), not to a line.
            $activity = $singleRequest.Activity

            foreach ($line in $singleRequest.Lines) {
                $key = "$activity|$($line.ItemName)|$($line.Branch)"

                if ($newest.ContainsKey($key) -and $line.Quantity -lt $newest[$key].Quantity) {
                    $activityText = $activity
                    if (-not $activityText) {
                        $activityText = '(no activity)'
                    }
                    Write-Warning "$($line.Branch): you lowered the amount of '$($line.ItemName)' you need for activity '$activityText' from $($newest[$key].Quantity) to $($line.Quantity). Are you sure?"
                }

                $newest[$key] = [pscustomobject]@{
                    Activity = $activity
                    ItemName = $line.ItemName
                    Branch   = $line.Branch
                    Quantity = $line.Quantity
                }
            }
        }

        # Step 2: the highest quantity per activity + item, over all branches.
        # One entry per key "<activity>|<item>", e.g. 'Zomerkamp 2027|Schild':
        #   Activity = 'Zomerkamp 2027'
        #   ItemName = 'Schild'
        #   Quantity = 6                     # highest quantity seen so far
        #   Branches = List[string] Wouters  # branch(es) that asked for that quantity
        #   RequestedBy = List[string] Wouters, Jonggivers  # every branch that asked for it
        $merged = @{}
        foreach ($line in $newest.Values) {
            $key = "$($line.Activity)|$($line.ItemName)"

            # First time this activity + item is seen: store it as the current highest request.
            if (-not $merged.ContainsKey($key)) {
                $branches = [System.Collections.Generic.List[string]]::new()
                $branches.Add($line.Branch)
                $merged[$key] = [pscustomobject]@{
                    Activity    = $line.Activity
                    ItemName    = $line.ItemName
                    Quantity    = $line.Quantity
                    Branches    = $branches
                    RequestedBy = [System.Collections.Generic.List[string]]@($line.Branch)
                }
                continue
            }

            $current = $merged[$key]
            # Step 1 left one line per branch, so no branch is added twice. Unlike Branches,
            # this list is never cleared.
            $current.RequestedBy.Add($line.Branch)
            if ($line.Quantity -gt $current.Quantity) {
                # Higher: new highest request, so only this branch remains.
                $current.Quantity = $line.Quantity
                $current.Branches.Clear()
                $current.Branches.Add($line.Branch)
            }
            elseif ($line.Quantity -eq $current.Quantity) {
                # Equal: a tie. Step 1 left one line per branch, so no branch is added twice.
                $current.Branches.Add($line.Branch)
            }
        }

        # Step 3: the output. Each entry now holds its final highest request.
        # Sorted by activity and item, so the output never depends on the order of the files.
        foreach ($entry in ($merged.Values | Sort-Object -Property Activity, ItemName)) {
            # Sorted too: a tie lists the same branches in the same order on every run.
            $highestRequestBy = @($entry.Branches | Sort-Object)

            # More than one branch left at the end means a real tie between different branches
            # (a higher quantity cleared the list).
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
                RequestedBy      = @($entry.RequestedBy | Sort-Object)
            }
        }
    }
}
