function Set-ScoutBranch {
    <#
    .SYNOPSIS
        Wijzigt de omschrijving van een tak.
    .DESCRIPTION
        De naam is de sleutel waarmee activiteiten en aanvragen naar de tak verwijzen
        en kan daarom niet gewijzigd worden.
    .PARAMETER Name
        Naam van de tak.
    .PARAMETER Description
        Nieuwe omschrijving.
    .PARAMETER PassThru
        Geeft de gewijzigde tak terug.
    .EXAMPLE
        Set-ScoutBranch -Name 'Wouters' -Description '8 tot 11 jaar, 24 leden'
    .INPUTS
        Objecten met een eigenschap Name, bijvoorbeeld uit Get-ScoutBranch.
    .OUTPUTS
        ScoutAutomation.Branch, enkel met -PassThru.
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
                        -Message "De tak '$Name' bestaat niet."))
            return
        }

        $branch = $data.Items[$index]
        if ($PSCmdlet.ShouldProcess($branch.Name, "Omschrijving wijzigen naar '$Description'")) {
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
