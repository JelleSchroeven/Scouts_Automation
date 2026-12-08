function Remove-ScoutActivity {
    <#
    .SYNOPSIS
        Verwijdert een activiteit.
    .DESCRIPTION
        Verwijdert de activiteit uit de lijst. Takken en materiaal blijven bestaan.
    .PARAMETER Name
        Naam van de activiteit.
    .EXAMPLE
        Remove-ScoutActivity -Name 'Testweekend'
    .EXAMPLE
        Get-ScoutActivity | Where-Object EndDate -lt (Get-Date).AddYears(-2) | Remove-ScoutActivity -WhatIf

        Toont welke activiteiten van meer dan twee jaar geleden verwijderd zouden worden.
    .INPUTS
        Objecten met een eigenschap Name, bijvoorbeeld uit Get-ScoutActivity.
    .OUTPUTS
        Geen.
    .LINK
        Get-ScoutActivity
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType([void])]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Activiteit')]
        [ValidateNotNullOrEmpty()]
        [string]
        $Name
    )

    begin {
        try {
            $data = Read-ScoutData -Entity Activity
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        $changed = $false
    }

    process {
        $index = Get-ScoutRecordIndex -List $data.Items -KeyProperty 'Name' -Key $Name
        if ($index -lt 0) {
            $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'ActivityNotFound' -Category ObjectNotFound -TargetObject $Name `
                        -Message "De activiteit '$Name' bestaat niet."))
            return
        }

        $activityName = $data.Items[$index].Name
        if ($PSCmdlet.ShouldProcess($activityName, 'Activiteit verwijderen')) {
            $data.Items.RemoveAt($index)
            $changed = $true
        }
    }

    end {
        if (-not $changed) {
            return
        }
        try {
            $null = Save-ScoutData -Entity Activity -Items $data.Items -ExpectedVersion $data.Version
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
    }
}
