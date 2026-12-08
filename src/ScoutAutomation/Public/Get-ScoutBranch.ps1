function Get-ScoutBranch {
    <#
    .SYNOPSIS
        Haalt de takken van de scoutsgroep op.
    .DESCRIPTION
        Geeft de geregistreerde takken terug (bijvoorbeeld Kapoenen, Wouters, Jonggivers).
        Zonder parameters worden alle takken getoond. -Name aanvaardt wildcards.
    .PARAMETER Name
        Naam van de tak. Wildcards zijn toegelaten.
    .EXAMPLE
        Get-ScoutBranch

        Toont alle takken.
    .EXAMPLE
        Get-ScoutBranch -Name 'J*'

        Toont alle takken waarvan de naam met J begint.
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
                            -Message "De tak '$pattern' bestaat niet."))
            }
        }
    }
}
