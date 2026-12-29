function Test-ScoutTruckLoad {
    <#
    .SYNOPSIS
        Compares the total weight of each activity with the maximum load of the truck.
    .DESCRIPTION
        Takes the output of Merge-ScoutRequest (the combined need per activity and item),
        multiplies each quantity by the weight per piece from the catalogue, and compares the
        total with the maximum load of the truck:

            Below Truck.WarningThresholdPercent (default 90)   OK
            From that percentage up to and including 100%      WARNING, with a warning
            Above 100%                                         TOO HEAVY, with an error

        The maximum load is, in this order: -MaxLoadKg, the MaxLoadKg of the activity (the
        truck rented for it, see Set-ScoutActivity), or Truck.MaxLoadKg from the configuration.

        The error (TruckOverloaded) says how many kg the load is overweight. It is non-terminating: the result is still returned and the
        other activities are still checked. Use -ErrorAction Stop to stop on it.

        Like Merge-ScoutRequest, the check works per activity: every activity is one load.
        The full need is weighed, also what is not in stock, because shortages are bought
        and then have to go on the truck as well.

        If an item is not in the catalogue, its weight is unknown. That activity then gets an
        error (ItemNotFound) and no result, because a total that is too low could wrongly
        look safe.
    .PARAMETER InputObject
        The combined need (ScoutAutomation.MergedRequestLine), as Merge-ScoutRequest returns it.
    .PARAMETER MaxLoadKg
        Maximum load of the truck in kilograms, for a one-time check with another truck.
        Applies to all activities and changes nothing that is saved.
    .EXAMPLE
        Import-ScoutRequest | Merge-ScoutRequest | Test-ScoutTruckLoad

        Shows the total weight, the maximum load and the status per activity.
    .EXAMPLE
        $need | Test-ScoutTruckLoad -ErrorAction SilentlyContinue | Where-Object Status -eq 'TOO HEAVY'

        Shows only the activities that are too heavy, without error messages.
    .EXAMPLE
        Import-ScoutRequest | Merge-ScoutRequest | Test-ScoutTruckLoad -MaxLoadKg 12000

        Checks whether everything fits on a larger truck, without saving that truck.
    .INPUTS
        ScoutAutomation.MergedRequestLine.
    .OUTPUTS
        ScoutAutomation.TruckLoad: Activity, TotalWeightKg, MaxLoadKg, OverweightKg (0 if
        it fits), LoadPercent (rounded to 2 decimals) and Status (OK, WARNING or TOO HEAVY).
    .LINK
        Merge-ScoutRequest
    .LINK
        Set-ScoutActivity
    .LINK
        Get-ScoutItem
    #>
    [CmdletBinding()]
    [OutputType('ScoutAutomation.TruckLoad')]
    param(
        # AllowEmptyCollection: -InputObject @() (nothing requested) is not an error.
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [AllowEmptyCollection()]
        [PSTypeName('ScoutAutomation.MergedRequestLine')]
        [object[]]
        $InputObject,

        [Parameter()]
        [ValidateRange(1, 1000000)]
        [double]
        $MaxLoadKg
    )

    begin {
        # Also stops here if no configuration is loaded.
        try {
            $catalogue = (Read-ScoutData -Entity Item).Items
            $activities = (Read-ScoutData -Entity Activity).Items
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }

        # Decimal instead of double: 3 x 0.1 kg is exactly 0.3 kg, so a load of exactly
        # 100% never becomes too heavy because of a rounding error.
        $weightByItem = @{}
        foreach ($item in $catalogue) {
            $weightByItem[$item.Name] = ConvertTo-ScoutDecimal -Value $item.WeightKg
        }

        # The truck per activity; an activity without its own truck gets the default.
        $defaultLimitKg = ConvertTo-ScoutDecimal -Value $script:ScoutConfig.Truck.MaxLoadKg
        $limitByActivity = @{}
        if ($PSBoundParameters.ContainsKey('MaxLoadKg')) {
            $defaultLimitKg = ConvertTo-ScoutDecimal -Value $MaxLoadKg
        }
        else {
            foreach ($activity in $activities) {
                if ($null -ne $activity.MaxLoadKg) {
                    $limitByActivity[$activity.Name] = ConvertTo-ScoutDecimal -Value $activity.MaxLoadKg
                }
            }
        }
        $warningPercent = ConvertTo-ScoutDecimal -Value $script:ScoutConfig.Truck.WarningThresholdPercent

        # One entry per activity, in the order in which the activities arrive.
        $loads = [ordered]@{}
    }

    process {
        foreach ($line in $InputObject) {
            # Requests without an activity have an empty key and form a load of their own.
            $key = "$($line.Activity)"
            if (-not $loads.Contains($key)) {
                $loads[$key] = [pscustomobject]@{
                    Activity      = $line.Activity
                    TotalWeightKg = [decimal]0
                    UnknownItems  = [System.Collections.Generic.List[string]]::new()
                }
            }

            if ($weightByItem.ContainsKey($line.ItemName)) {
                $loads[$key].TotalWeightKg += $line.Quantity * $weightByItem[$line.ItemName]
            }
            else {
                $loads[$key].UnknownItems.Add($line.ItemName)
            }
        }
    }

    end {
        foreach ($load in $loads.Values) {
            $activityText = $load.Activity
            if (-not $activityText) {
                $activityText = '(no activity)'
            }

            if ($load.UnknownItems.Count -gt 0) {
                $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ItemNotFound' -Category ObjectNotFound -TargetObject $load.Activity `
                            -Message "The load for activity '$activityText' cannot be calculated. Not in the catalogue: $($load.UnknownItems -join ', ')."))
                continue
            }

            $truckLimitKg = $defaultLimitKg
            if ($limitByActivity.ContainsKey("$($load.Activity)")) {
                $truckLimitKg = $limitByActivity["$($load.Activity)"]
            }

            # The status uses the exact percentage. Rounding is only for display: 100.001%
            # is shown as 100 but is still too heavy.
            $percent = $load.TotalWeightKg * 100 / $truckLimitKg
            $overweightKg = [Math]::Max([decimal]0, $load.TotalWeightKg - $truckLimitKg)
            $status = 'OK'
            if ($overweightKg -gt 0) {
                $status = 'TOO HEAVY'
            }
            elseif ($percent -ge $warningPercent) {
                $status = 'WARNING'
            }

            $result = [pscustomobject]@{
                PSTypeName    = 'ScoutAutomation.TruckLoad'
                Activity      = $load.Activity
                TotalWeightKg = $load.TotalWeightKg
                MaxLoadKg     = $truckLimitKg
                OverweightKg  = $overweightKg
                LoadPercent   = [Math]::Round($percent, 2)
                Status        = $status
            }
            # Return the result before the error, so it is not lost with -ErrorAction Stop.
            $result

            $summary = "$($result.TotalWeightKg) kg of at most $truckLimitKg kg ($($result.LoadPercent)%)"
            if ($status -eq 'TOO HEAVY') {
                $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'TruckOverloaded' -Category LimitsExceeded -TargetObject $result `
                            -Message "The truck is $overweightKg kg overweight for activity '$activityText': $summary."))
            }
            elseif ($status -eq 'WARNING') {
                Write-Warning "The truck is almost full for activity '$activityText': $summary."
            }
        }
    }
}
