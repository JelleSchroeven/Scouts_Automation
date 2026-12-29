function New-ScoutActivity {
    <#
    .SYNOPSIS
        Registers a new activity, such as a camp or weekend.
    .DESCRIPTION
        An activity has a unique name, a start and end date, an optional location and the
        branches that take part. All branches must already be registered (New-ScoutBranch).
        The material requests of the branches are linked to an activity
        later.
    .PARAMETER Name
        Unique name, for example 'Zomerkamp 2027'.
    .PARAMETER StartDate
        First day of the activity.
    .PARAMETER EndDate
        Last day of the activity. Cannot be before the start date.
    .PARAMETER Location
        Optional location.
    .PARAMETER Branch
        Branches that take part.
    .PARAMETER MaxLoadKg
        Maximum load in kilograms of the truck that is rented for this activity. Without it (or
        with 0), Truck.MaxLoadKg from the configuration applies. Can be set later with
        Set-ScoutActivity.
    .EXAMPLE
        New-ScoutActivity -Name 'Zomerkamp 2027' -StartDate 2027-07-21 -EndDate 2027-07-31 -Location 'Bütgenbach' -Branch 'Wouters', 'Jonggivers'
    .EXAMPLE
        New-ScoutActivity -Name 'Weekend maart' -StartDate 2027-03-05 -EndDate 2027-03-07 -Branch 'Wouters' -MaxLoadKg 735

        Registers a weekend with a rented truck that can carry 735 kg.
    .INPUTS
        Objects with the properties Name, StartDate, EndDate, Location, Branch and MaxLoadKg.
    .OUTPUTS
        ScoutAutomation.Activity
    .LINK
        Get-ScoutActivity
    .LINK
        New-ScoutBranch
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType('ScoutAutomation.Activity')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [Alias('Activiteit')]
        [ValidateNotNullOrEmpty()]
        [ValidateLength(1, 64)]
        [string]
        $Name,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('Startdatum')]
        [datetime]
        $StartDate,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('Einddatum')]
        [datetime]
        $EndDate,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('Locatie')]
        [ValidateLength(0, 128)]
        [string]
        $Location = '',

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('Tak', 'Branches')]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $Branch,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('MaxLaadgewichtKg')]
        [ValidateRange(0, 1000000)]
        [double]
        $MaxLoadKg = 0
    )

    begin {
        try {
            $data = Read-ScoutData -Entity Activity
            $knownBranches = (Read-ScoutData -Entity Branch).Items
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        $added = [System.Collections.Generic.List[object]]::new()
    }

    process {
        $Name = $Name.Trim()

        if ((Get-ScoutRecordIndex -List $data.Items -KeyProperty 'Name' -Key $Name) -ge 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ActivityAlreadyExists' -Category ResourceExists -TargetObject $Name `
                        -Message "The activity '$Name' already exists. Use Set-ScoutActivity to change it."))
            return
        }

        if ($EndDate.Date -lt $StartDate.Date) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ActivityInvalidPeriod' -Category InvalidArgument -TargetObject $Name `
                        -Message "The end date ($($EndDate.ToString('yyyy-MM-dd'))) is before the start date ($($StartDate.ToString('yyyy-MM-dd')))."))
            return
        }

        try {
            $branchNames = Resolve-ScoutBranchName -Name $Branch -KnownBranch $knownBranches
        }
        catch {
            $PSCmdlet.WriteError($_)
            return
        }

        $activity = ConvertTo-ScoutObject -Entity Activity -InputObject ([pscustomobject]@{
                Name      = $Name
                StartDate = $StartDate.Date
                EndDate   = $EndDate.Date
                Location  = $Location
                Branches  = $branchNames
                MaxLoadKg = $MaxLoadKg
            })

        $period = '{0:yyyy-MM-dd} to {1:yyyy-MM-dd}' -f $StartDate, $EndDate
        if ($PSCmdlet.ShouldProcess($Name, "Register activity ($period, branches: $($branchNames -join ', '))")) {
            $data.Items.Add($activity)
            $added.Add($activity)
        }
    }

    end {
        if ($added.Count -eq 0) {
            return
        }
        try {
            $null = Save-ScoutData -Entity Activity -Items $data.Items -ExpectedVersion $data.Version
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        $added
    }
}
