function New-ScoutBranch {
    <#
    .SYNOPSIS
        Registreert een nieuwe tak.
    .DESCRIPTION
        Voegt een tak toe aan de lijst van takken. Enkel geregistreerde takken kunnen
        aan een activiteit gekoppeld worden en (later) materiaal aanvragen.
    .PARAMETER Name
        Unieke naam van de tak, bijvoorbeeld 'Wouters'.
    .PARAMETER Description
        Optionele omschrijving, bijvoorbeeld de leeftijdsgroep.
    .EXAMPLE
        New-ScoutBranch -Name 'Wouters' -Description '8 tot 11 jaar'
    .EXAMPLE
        'Kapoenen', 'Wouters', 'Jonggivers', 'Givers' | New-ScoutBranch

        Registreert meerdere takken in één keer.
    .INPUTS
        System.String of objecten met de eigenschappen Name en Description.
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
                        -Message "De tak '$Name' bestaat al."))
            return
        }

        $branch = ConvertTo-ScoutObject -Entity Branch -InputObject ([pscustomobject]@{
                Name        = $Name
                Description = $Description
            })

        if ($PSCmdlet.ShouldProcess($Name, 'Tak registreren')) {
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
