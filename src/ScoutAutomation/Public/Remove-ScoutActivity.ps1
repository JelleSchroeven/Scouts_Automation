function Remove-ScoutActivity {
    <#
    .SYNOPSIS
        Removes an activity.
    .DESCRIPTION
        Removes the activity from the list. Branches and material are kept.
    .PARAMETER Name
        Name of the activity.
    .EXAMPLE
        Remove-ScoutActivity -Name 'Testweekend'
    .EXAMPLE
        Get-ScoutActivity | Where-Object EndDate -lt (Get-Date).AddYears(-2) | Remove-ScoutActivity -WhatIf

        Shows which activities from more than two years ago would be removed.
    .INPUTS
        Objects with a property Name, for example from Get-ScoutActivity.
    .OUTPUTS
        None.
    .LINK
        Get-ScoutActivity
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType([void])]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Activiteit')]
        [ValidateNotNullOrEmpty()]
        [string]
        $Name
    )

    begin {
        try {
            $data = Read-ScoutData -Entity Activity
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        $changed = $false
    }

    process {
        $index = Get-ScoutRecordIndex -List $data.Items -KeyProperty 'Name' -Key $Name
        if ($index -lt 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ActivityNotFound' -Category ObjectNotFound -TargetObject $Name `
                        -Message "The activity '$Name' does not exist."))
            return
        }

        $activityName = $data.Items[$index].Name
        if ($PSCmdlet.ShouldProcess($activityName, 'Remove activity')) {
            $data.Items.RemoveAt($index)
            $changed = $true
        }
    }

    end {
        if (-not $changed) {
            return
        }
        try {
            $null = Save-ScoutData -Entity Activity -Items $data.Items -ExpectedVersion $data.Version
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
    }
}
