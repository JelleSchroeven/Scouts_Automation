function Remove-ScoutBranch {
    <#
    .SYNOPSIS
        Verwijdert een tak.
    .DESCRIPTION
        Een tak die nog aan een activiteit gekoppeld is, wordt niet verwijderd. Haal de
        tak eerst uit die activiteiten met Set-ScoutActivity, zodat er nooit een
        activiteit verwijst naar een tak die niet meer bestaat.
    .PARAMETER Name
        Naam van de tak.
    .EXAMPLE
        Remove-ScoutBranch -Name 'Jins'
    .EXAMPLE
        Get-ScoutBranch -Name 'Test*' | Remove-ScoutBranch -WhatIf
    .INPUTS
        Objecten met een eigenschap Name, bijvoorbeeld uit Get-ScoutBranch.
    .OUTPUTS
        Geen.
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
                        -Message "De tak '$Name' bestaat niet."))
            return
        }

        $branchName = $data.Items[$index].Name
        $usedBy = @($activities | Where-Object { $_.Branches -contains $branchName } | ForEach-Object { $_.Name })
        if ($usedBy.Count -gt 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'BranchInUse' -Category ResourceBusy -TargetObject $branchName `
                        -Message "De tak '$branchName' is nog gekoppeld aan: $($usedBy -join ', '). Haal de tak eerst uit die activiteiten."))
            return
        }

        if ($PSCmdlet.ShouldProcess($branchName, 'Tak verwijderen')) {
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
