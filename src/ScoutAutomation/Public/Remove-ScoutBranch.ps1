function Remove-ScoutBranch {
    <#
    .SYNOPSIS
        Removes a branch.
    .DESCRIPTION
        A branch that is still linked to an activity is not removed. First take the branch out
        of those activities with Set-ScoutActivity, so an activity never refers to a branch
        that no longer exists.
    .PARAMETER Name
        Name of the branch.
    .EXAMPLE
        Remove-ScoutBranch -Name 'Jins'
    .EXAMPLE
        Get-ScoutBranch -Name 'Test*' | Remove-ScoutBranch -WhatIf
    .INPUTS
        Objects with a property Name, for example from Get-ScoutBranch.
    .OUTPUTS
        None.
    .LINK
        Get-ScoutBranch
    .LINK
        Set-ScoutActivity
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType([void])]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Tak')]
        [ValidateNotNullOrEmpty()]
        [string]
        $Name
    )

    begin {
        try {
            $data = Read-ScoutData -Entity Branch
            $activities = (Read-ScoutData -Entity Activity).Items
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        $changed = $false
    }

    process {
        $index = Get-ScoutRecordIndex -List $data.Items -KeyProperty 'Name' -Key $Name
        if ($index -lt 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'BranchNotFound' -Category ObjectNotFound -TargetObject $Name `
                        -Message "The branch '$Name' does not exist."))
            return
        }

        $branchName = $data.Items[$index].Name
        $usedBy = @($activities | Where-Object { $_.Branches -contains $branchName } | ForEach-Object { $_.Name })
        if ($usedBy.Count -gt 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'BranchInUse' -Category ResourceBusy -TargetObject $branchName `
                        -Message "The branch '$branchName' is still linked to: $($usedBy -join ', '). Take the branch out of those activities first."))
            return
        }

        if ($PSCmdlet.ShouldProcess($branchName, 'Remove branch')) {
            $data.Items.RemoveAt($index)
            $changed = $true
        }
    }

    end {
        if (-not $changed) {
            return
        }
        try {
            $null = Save-ScoutData -Entity Branch -Items $data.Items -ExpectedVersion $data.Version
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
    }
}
