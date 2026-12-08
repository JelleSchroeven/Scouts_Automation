function Set-ScoutActivity {
    <#
    .SYNOPSIS
        Wijzigt een bestaande activiteit.
    .DESCRIPTION
        Past de periode, de locatie of de deelnemende takken van een activiteit aan.
        Enkel de opgegeven parameters worden gewijzigd. -Branch vervangt de volledige
        lijst van takken, alle takken moeten bestaan.
    .PARAMETER Name
        Naam van de activiteit.
    .PARAMETER StartDate
        Nieuwe startdatum.
    .PARAMETER EndDate
        Nieuwe einddatum.
    .PARAMETER Location
        Nieuwe locatie.
    .PARAMETER Branch
        Nieuwe lijst van deelnemende takken (vervangt de bestaande lijst).
    .PARAMETER PassThru
        Geeft de gewijzigde activiteit terug.
    .EXAMPLE
        Set-ScoutActivity -Name 'Zomerkamp 2027' -Branch 'Wouters', 'Jonggivers', 'Givers'

        Voegt de Givers toe aan het kamp (de volledige lijst wordt opgegeven).
    .EXAMPLE
        Set-ScoutActivity -Name 'Zomerkamp 2027' -EndDate 2027-08-01 -WhatIf
    .INPUTS
        Objecten met een eigenschap Name, bijvoorbeeld uit Get-ScoutActivity.
    .OUTPUTS
        ScoutAutomation.Activity, enkel met -PassThru.
    .LINK
        Get-ScoutActivity
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType('ScoutAutomation.Activity')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Activiteit')]
        [ValidateNotNullOrEmpty()]
        [string]
        $Name,

        [Parameter()]
        [Alias('Startdatum')]
        [datetime]
        $StartDate,

        [Parameter()]
        [Alias('Einddatum')]
        [datetime]
        $EndDate,

        [Parameter()]
        [Alias('Locatie')]
        [AllowEmptyString()]
        [ValidateLength(0, 128)]
        [string]
        $Location,

        [Parameter()]
        [Alias('Tak')]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $Branch,

        [Parameter()]
        [switch]
        $PassThru
    )

    begin {
        try {
            $data = Read-ScoutData -Entity Activity
            $knownBranches = (Read-ScoutData -Entity Branch).Items
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        $updated = [System.Collections.Generic.List[object]]::new()
    }

    process {
        $index = Get-ScoutRecordIndex -List $data.Items -KeyProperty 'Name' -Key $Name
        if ($index -lt 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ActivityNotFound' -Category ObjectNotFound -TargetObject $Name `
                        -Message "De activiteit '$Name' bestaat niet."))
            return
        }
        $activity = $data.Items[$index]

        # Eerst de nieuwe waarden bepalen en controleren, pas daarna iets wijzigen.
        $newStart = $activity.StartDate
        $newEnd = $activity.EndDate
        if ($PSBoundParameters.ContainsKey('StartDate')) { $newStart = $StartDate.Date }
        if ($PSBoundParameters.ContainsKey('EndDate')) { $newEnd = $EndDate.Date }
        if ($newEnd -lt $newStart) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ActivityInvalidPeriod' -Category InvalidArgument -TargetObject $activity.Name `
                        -Message "De einddatum ($($newEnd.ToString('yyyy-MM-dd'))) ligt voor de startdatum ($($newStart.ToString('yyyy-MM-dd')))."))
            return
        }

        $newBranches = $activity.Branches
        if ($PSBoundParameters.ContainsKey('Branch')) {
            try {
                $newBranches = Resolve-ScoutBranchName -Name $Branch -KnownBranch $knownBranches
            }
            catch {
                $PSCmdlet.WriteError($_)
                return
            }
        }

        $changes = [System.Collections.Generic.List[string]]::new()
        if ($PSBoundParameters.ContainsKey('StartDate') -or $PSBoundParameters.ContainsKey('EndDate')) {
            $changes.Add(('periode {0:yyyy-MM-dd} tot {1:yyyy-MM-dd}' -f $newStart, $newEnd))
        }
        if ($PSBoundParameters.ContainsKey('Location')) { $changes.Add("locatie '$Location'") }
        if ($PSBoundParameters.ContainsKey('Branch')) { $changes.Add("takken $($newBranches -join ', ')") }

        if ($changes.Count -eq 0) {
            Write-Warning "Geen wijzigingen opgegeven voor '$($activity.Name)'."
            return
        }

        if ($PSCmdlet.ShouldProcess($activity.Name, "Activiteit wijzigen: $($changes -join ', ')")) {
            $activity.StartDate = $newStart
            $activity.EndDate = $newEnd
            $activity.Branches = [string[]]$newBranches
            if ($PSBoundParameters.ContainsKey('Location')) { $activity.Location = $Location }
            $updated.Add($activity)
        }
    }

    end {
        if ($updated.Count -eq 0) {
            return
        }
        try {
            $null = Save-ScoutData -Entity Activity -Items $data.Items -ExpectedVersion $data.Version
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        if ($PassThru) {
            $updated
        }
    }
}
