function Set-ScoutActivity {
    <#
    .SYNOPSIS
        Changes an existing activity.
    .DESCRIPTION
        Changes the period, the location, the participating branches or the maximum load
        of the truck of an activity. Only
        the given parameters are changed. -Branch replaces the full list of branches, and all
        branches must exist.
    .PARAMETER Name
        Name of the activity.
    .PARAMETER StartDate
        New start date.
    .PARAMETER EndDate
        New end date.
    .PARAMETER Location
        New location.
    .PARAMETER Branch
        New list of participating branches (replaces the existing list).
    .PARAMETER MaxLoadKg
        Maximum load in kilograms of the truck that is rented for this activity. 0 removes it,
        so Truck.MaxLoadKg from the configuration applies again.
    .PARAMETER PassThru
        Returns the changed activity.
    .EXAMPLE
        Set-ScoutActivity -Name 'Zomerkamp 2027' -Branch 'Wouters', 'Jonggivers', 'Givers'

        Adds the Givers to the camp (the full list is given).
    .EXAMPLE
        Set-ScoutActivity -Name 'Zomerkamp 2027' -EndDate 2027-08-01 -WhatIf
    .EXAMPLE
        Set-ScoutActivity -Name 'Zomerkamp 2027' -MaxLoadKg 3500

        Registers that a truck for 3500 kg is rented for the camp. Test-ScoutTruckLoad uses it.
    .INPUTS
        Objects with a property Name, for example from Get-ScoutActivity.
    .OUTPUTS
        ScoutAutomation.Activity, only with -PassThru.
    .LINK
        Get-ScoutActivity
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType('ScoutAutomation.Activity')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Activiteit')]
        [ValidateNotNullOrEmpty()]
        [string]
        $Name,

        [Parameter()]
        [Alias('Startdatum')]
        [datetime]
        $StartDate,

        [Parameter()]
        [Alias('Einddatum')]
        [datetime]
        $EndDate,

        [Parameter()]
        [Alias('Locatie')]
        [AllowEmptyString()]
        [ValidateLength(0, 128)]
        [string]
        $Location,

        [Parameter()]
        [Alias('Tak')]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $Branch,

        [Parameter()]
        [Alias('MaxLaadgewichtKg')]
        [ValidateRange(0, 1000000)]
        [double]
        $MaxLoadKg,

        [Parameter()]
        [switch]
        $PassThru
    )

    begin {
        try {
            $data = Read-ScoutData -Entity Activity
            $knownBranches = (Read-ScoutData -Entity Branch).Items
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        $updated = [System.Collections.Generic.List[object]]::new()
    }

    process {
        $index = Get-ScoutRecordIndex -List $data.Items -KeyProperty 'Name' -Key $Name
        if ($index -lt 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ActivityNotFound' -Category ObjectNotFound -TargetObject $Name `
                        -Message "The activity '$Name' does not exist."))
            return
        }
        $activity = $data.Items[$index]

        # First determine and check the new values, only then change anything.
        $newStart = $activity.StartDate
        $newEnd = $activity.EndDate
        if ($PSBoundParameters.ContainsKey('StartDate')) { $newStart = $StartDate.Date }
        if ($PSBoundParameters.ContainsKey('EndDate')) { $newEnd = $EndDate.Date }
        if ($newEnd -lt $newStart) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ActivityInvalidPeriod' -Category InvalidArgument -TargetObject $activity.Name `
                        -Message "The end date ($($newEnd.ToString('yyyy-MM-dd'))) is before the start date ($($newStart.ToString('yyyy-MM-dd')))."))
            return
        }

        $newBranches = $activity.Branches
        if ($PSBoundParameters.ContainsKey('Branch')) {
            try {
                $newBranches = Resolve-ScoutBranchName -Name $Branch -KnownBranch $knownBranches
            }
            catch {
                $PSCmdlet.WriteError($_)
                return
            }
        }

        $changes = [System.Collections.Generic.List[string]]::new()
        if ($PSBoundParameters.ContainsKey('StartDate') -or $PSBoundParameters.ContainsKey('EndDate')) {
            $changes.Add(('period {0:yyyy-MM-dd} to {1:yyyy-MM-dd}' -f $newStart, $newEnd))
        }
        if ($PSBoundParameters.ContainsKey('Location')) { $changes.Add("location '$Location'") }
        if ($PSBoundParameters.ContainsKey('Branch')) { $changes.Add("branches $($newBranches -join ', ')") }
        if ($PSBoundParameters.ContainsKey('MaxLoadKg')) {
            if ($MaxLoadKg -gt 0) { $changes.Add("maximum load $MaxLoadKg kg") }
            else { $changes.Add('maximum load from the configuration') }
        }

        if ($changes.Count -eq 0) {
            Write-Warning "No changes given for '$($activity.Name)'."
            return
        }

        if ($PSCmdlet.ShouldProcess($activity.Name, "Change activity: $($changes -join ', ')")) {
            $activity.StartDate = $newStart
            $activity.EndDate = $newEnd
            $activity.Branches = [string[]]$newBranches
            if ($PSBoundParameters.ContainsKey('Location')) { $activity.Location = $Location }
            if ($PSBoundParameters.ContainsKey('MaxLoadKg')) {
                $activity.MaxLoadKg = $null
                if ($MaxLoadKg -gt 0) { $activity.MaxLoadKg = $MaxLoadKg }
            }
            $updated.Add($activity)
        }
    }

    end {
        if ($updated.Count -eq 0) {
            return
        }
        try {
            $null = Save-ScoutData -Entity Activity -Items $data.Items -ExpectedVersion $data.Version
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        if ($PassThru) {
            $updated
        }
    }
}
