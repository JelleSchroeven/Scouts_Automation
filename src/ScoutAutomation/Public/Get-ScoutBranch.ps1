function Get-ScoutBranch {
    <#
    .SYNOPSIS
        Gets the branches of the scout group.
    .DESCRIPTION
        Returns the registered branches (for example Kapoenen, Wouters, Jonggivers).
        Without parameters all branches are shown. -Name accepts wildcards.
    .PARAMETER Name
        Name of the branch. Wildcards are allowed.
    .EXAMPLE
        Get-ScoutBranch

        Shows all branches.
    .EXAMPLE
        Get-ScoutBranch -Name 'J*'

        Shows all branches with a name that starts with J.
    .INPUTS
        System.String
    .OUTPUTS
        ScoutAutomation.Branch
    .LINK
        New-ScoutBranch
    #>
    [CmdletBinding()]
    [OutputType('ScoutAutomation.Branch')]
    param(
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Tak')]
        [SupportsWildcards()]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $Name
    )

    begin {
        try {
            $branches = (Read-ScoutData -Entity Branch).Items
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
    }

    process {
        if (-not $Name) {
            $branches
            return
        }

        foreach ($pattern in $Name) {
            $found = @($branches | Where-Object { $_.Name -like $pattern })
            $found

            if ($found.Count -eq 0 -and -not [WildcardPattern]::ContainsWildcardCharacters($pattern)) {
                $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'BranchNotFound' -Category ObjectNotFound -TargetObject $pattern `
                            -Message "The branch '$pattern' does not exist."))
            }
        }
    }
}
