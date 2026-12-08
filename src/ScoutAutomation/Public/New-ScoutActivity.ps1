function New-ScoutActivity {
    <#
    .SYNOPSIS
        Registreert een nieuwe activiteit, zoals een kamp of weekend.
    .DESCRIPTION
        Een activiteit heeft een unieke naam, een begin- en einddatum, een optionele
        locatie en de takken die deelnemen. Alle takken moeten al geregistreerd zijn
        (New-ScoutBranch). De materiaalaanvragen van de takken worden later aan een
        activiteit gekoppeld.
    .PARAMETER Name
        Unieke naam, bijvoorbeeld 'Zomerkamp 2027'.
    .PARAMETER StartDate
        Eerste dag van de activiteit.
    .PARAMETER EndDate
        Laatste dag van de activiteit. Mag niet voor de startdatum liggen.
    .PARAMETER Location
        Optionele locatie.
    .PARAMETER Branch
        Takken die deelnemen.
    .EXAMPLE
        New-ScoutActivity -Name 'Zomerkamp 2027' -StartDate 2027-07-21 -EndDate 2027-07-31 -Location 'Bütgenbach' -Branch 'Wouters', 'Jonggivers'
    .INPUTS
        Objecten met de eigenschappen Name, StartDate, EndDate, Location en Branch.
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
        $Branch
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
                        -Message "De activiteit '$Name' bestaat al. Gebruik Set-ScoutActivity om ze te wijzigen."))
            return
        }

        if ($EndDate.Date -lt $StartDate.Date) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ActivityInvalidPeriod' -Category InvalidArgument -TargetObject $Name `
                        -Message "De einddatum ($($EndDate.ToString('yyyy-MM-dd'))) ligt voor de startdatum ($($StartDate.ToString('yyyy-MM-dd')))."))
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
            })

        $period = '{0:yyyy-MM-dd} tot {1:yyyy-MM-dd}' -f $StartDate, $EndDate
        if ($PSCmdlet.ShouldProcess($Name, "Activiteit registreren ($period, takken: $($branchNames -join ', '))")) {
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
