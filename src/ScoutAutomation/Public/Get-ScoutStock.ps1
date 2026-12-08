function Get-ScoutStock {
    <#
    .SYNOPSIS
        Haalt de voorraad van materiaalartikelen op.
    .DESCRIPTION
        Geeft per artikel de hoeveelheid in voorraad en het tijdstip van de laatste
        wijziging terug. Met -IncludeMissing worden ook artikelen uit de catalogus
        zonder voorraadregel getoond (met hoeveelheid 0), handig om te zien wat er
        nog nooit geteld werd.
    .PARAMETER ItemName
        Naam van het artikel. Wildcards zijn toegelaten.
    .PARAMETER IncludeMissing
        Toont ook catalogusartikelen zonder voorraadregel, met hoeveelheid 0.
    .EXAMPLE
        Get-ScoutStock

        Toont de volledige voorraad.
    .EXAMPLE
        Get-ScoutStock -IncludeMissing | Where-Object Quantity -eq 0

        Toont alle artikelen waarvan niets in voorraad is.
    .EXAMPLE
        Get-ScoutItem -Category Keuken | Get-ScoutStock

        Toont de voorraad van alle keukenartikelen.
    .INPUTS
        Objecten met een eigenschap Name of ItemName, bijvoorbeeld uit Get-ScoutItem.
    .OUTPUTS
        ScoutAutomation.Stock
    .LINK
        Set-ScoutStock
    #>
    [CmdletBinding()]
    [OutputType('ScoutAutomation.Stock')]
    param(
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Name', 'Artikel')]
        [SupportsWildcards()]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $ItemName,

        [Parameter()]
        [switch]
        $IncludeMissing
    )

    begin {
        try {
            $stock = [System.Collections.Generic.List[object]]::new((Read-ScoutData -Entity Stock).Items)

            if ($IncludeMissing) {
                foreach ($item in (Read-ScoutData -Entity Item).Items) {
                    if ((Get-ScoutRecordIndex -List $stock -KeyProperty 'ItemName' -Key $item.Name) -lt 0) {
                        $stock.Add((ConvertTo-ScoutObject -Entity Stock -InputObject ([pscustomobject]@{
                                        ItemName = $item.Name
                                        Quantity = 0
                                    })))
                    }
                }
            }
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
    }

    process {
        if (-not $ItemName) {
            $stock
            return
        }

        foreach ($pattern in $ItemName) {
            $found = @($stock | Where-Object { $_.ItemName -like $pattern })
            $found

            if ($found.Count -eq 0 -and -not [WildcardPattern]::ContainsWildcardCharacters($pattern)) {
                $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'StockNotFound' -Category ObjectNotFound -TargetObject $pattern `
                            -Message "Er is geen voorraad geregistreerd voor '$pattern'. Gebruik -IncludeMissing of Set-ScoutStock."))
            }
        }
    }
}
