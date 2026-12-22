function New-ScoutBranch {
    <#
    .SYNOPSIS
        Registers a new branch.
    .DESCRIPTION
        Adds a branch to the list of branches. Only registered branches can be linked to an
        activity and request material.
    .PARAMETER Name
        Unique name of the branch, for example 'Wouters'.
    .PARAMETER Description
        Optional description, for example the age group.
    .EXAMPLE
        New-ScoutBranch -Name 'Wouters' -Description '8 to 11 years'
    .EXAMPLE
        'Kapoenen', 'Wouters', 'Jonggivers', 'Givers' | New-ScoutBranch

        Registers several branches at once.
    .INPUTS
        System.String or objects with the properties Name and Description.
    .OUTPUTS
        ScoutAutomation.Branch
    .LINK
        Get-ScoutBranch
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType('ScoutAutomation.Branch')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Tak')]
        [ValidateNotNullOrEmpty()]
        [ValidateLength(1, 64)]
        [string]
        $Name,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('Omschrijving')]
        [ValidateLength(0, 256)]
        [string]
        $Description = ''
    )

    begin {
        try {
            $data = Read-ScoutData -Entity Branch
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        $added = [System.Collections.Generic.List[object]]::new()
    }

    process {
        $Name = $Name.Trim()

        if ((Get-ScoutRecordIndex -List $data.Items -KeyProperty 'Name' -Key $Name) -ge 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'BranchAlreadyExists' -Category ResourceExists -TargetObject $Name `
                        -Message "The branch '$Name' already exists."))
            return
        }

        $branch = ConvertTo-ScoutObject -Entity Branch -InputObject ([pscustomobject]@{
                Name        = $Name
                Description = $Description
            })

        if ($PSCmdlet.ShouldProcess($Name, 'Register branch')) {
            $data.Items.Add($branch)
            $added.Add($branch)
        }
    }

    end {
        if ($added.Count -eq 0) {
            return
        }
        try {
            $null = Save-ScoutData -Entity Branch -Items $data.Items -ExpectedVersion $data.Version
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        $added
    }
}
