function Get-ScoutActivity {
    <#
    .SYNOPSIS
        Gets activities (camps, weekends).
    .DESCRIPTION
        Returns the registered activities with their period, location and the branches that
        take part. With -Branch only activities of that branch are shown, with -Upcoming
        only activities that are not over yet.
    .PARAMETER Name
        Name of the activity. Wildcards are allowed.
    .PARAMETER Branch
        Only activities in which this branch takes part.
    .PARAMETER Upcoming
        Only activities with an end date of today or later.
    .EXAMPLE
        Get-ScoutActivity -Upcoming

        Shows all activities that are still to come or in progress.
    .EXAMPLE
        Get-ScoutActivity -Branch 'Wouters'

        Shows all activities of the Wouters.
    .INPUTS
        System.String
    .OUTPUTS
        ScoutAutomation.Activity
    .LINK
        New-ScoutActivity
    #>
    [CmdletBinding()]
    [OutputType('ScoutAutomation.Activity')]
    param(
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Activiteit')]
        [SupportsWildcards()]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $Name,

        [Parameter()]
        [Alias('Tak')]
        [ValidateNotNullOrEmpty()]
        [string]
        $Branch,

        [Parameter()]
        [switch]
        $Upcoming
    )

    begin {
        try {
            $activities = (Read-ScoutData -Entity Activity).Items
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }

        if ($Branch) {
            $activities = @($activities | Where-Object { $_.Branches -contains $Branch })
        }
        if ($Upcoming) {
            $today = (Get-Date).Date
            $activities = @($activities | Where-Object { $_.EndDate -ge $today })
        }
    }

    process {
        if (-not $Name) {
            $activities | Sort-Object -Property StartDate
            return
        }

        foreach ($pattern in $Name) {
            $found = @($activities | Where-Object { $_.Name -like $pattern } | Sort-Object -Property StartDate)
            $found

            if ($found.Count -eq 0 -and -not [WildcardPattern]::ContainsWildcardCharacters($pattern)) {
                $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ActivityNotFound' -Category ObjectNotFound -TargetObject $pattern `
                            -Message "The activity '$pattern' does not exist."))
            }
        }
    }
}
