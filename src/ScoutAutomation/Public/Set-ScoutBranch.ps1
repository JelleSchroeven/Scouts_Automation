function Set-ScoutBranch {
    <#
    .SYNOPSIS
        Changes the description of a branch.
    .DESCRIPTION
        The name is the key that activities and requests use to refer to the branch, so it
        cannot be changed.
    .PARAMETER Name
        Name of the branch.
    .PARAMETER Description
        New description.
    .PARAMETER PassThru
        Returns the changed branch.
    .EXAMPLE
        Set-ScoutBranch -Name 'Wouters' -Description '8 to 11 years, 24 members'
    .INPUTS
        Objects with a property Name, for example from Get-ScoutBranch.
    .OUTPUTS
        ScoutAutomation.Branch, only with -PassThru.
    .LINK
        Get-ScoutBranch
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType('ScoutAutomation.Branch')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Tak')]
        [ValidateNotNullOrEmpty()]
        [string]
        $Name,

        [Parameter(Mandatory, Position = 1)]
        [Alias('Omschrijving')]
        [AllowEmptyString()]
        [ValidateLength(0, 256)]
        [string]
        $Description,

        [Parameter()]
        [switch]
        $PassThru
    )

    begin {
        try {
            $data = Read-ScoutData -Entity Branch
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        $updated = [System.Collections.Generic.List[object]]::new()
    }

    process {
        $index = Get-ScoutRecordIndex -List $data.Items -KeyProperty 'Name' -Key $Name
        if ($index -lt 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'BranchNotFound' -Category ObjectNotFound -TargetObject $Name `
                        -Message "The branch '$Name' does not exist."))
            return
        }

        $branch = $data.Items[$index]
        if ($PSCmdlet.ShouldProcess($branch.Name, "Change description to '$Description'")) {
            $branch.Description = $Description
            $updated.Add($branch)
        }
    }

    end {
        if ($updated.Count -eq 0) {
            return
        }
        try {
            $null = Save-ScoutData -Entity Branch -Items $data.Items -ExpectedVersion $data.Version
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        if ($PassThru) {
            $updated
        }
    }
}
