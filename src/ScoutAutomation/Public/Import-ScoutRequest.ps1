function Import-ScoutRequest {
    <#
    .SYNOPSIS
        Leest de materiaalaanvragen van de takken in uit de inbox (CSV).
    .DESCRIPTION
        Elke tak plaatst één CSV-bestand met zijn materiaallijst in de inbox. Deze functie
        leest die bestanden in, controleert ze en geeft per geldig bestand één aanvraag terug.

        Verwacht formaat (scheidingsteken ';' of ',', zoals Excel het bewaart):

            Tak;Artikel;Aantal;Activiteit
            Wouters;Schild;6;Zomerkamp 2027
            Wouters;Tent 6p;4;Zomerkamp 2027

        De kolommen Tak en Activiteit zijn optioneel. Zonder kolom Tak wordt de tak uit de
        bestandsnaam gehaald: 'Wouters.csv' of 'wouters_zomerkamp.csv' is een aanvraag van
        de Wouters. Engelse kolomnamen (Branch, Item, Quantity, Activity) mogen ook.

        Controles per bestand: verplichte kolommen, één bestaande tak per bestand, elk artikel
        bestaat in de catalogus en staat er maar één keer in, elk aantal is een geheel getal
        van 1 tot 100000, en een opgegeven activiteit bestaat en de tak neemt eraan deel.

        Een ongeldig bestand geeft een niet-blokkerende fout (foutcode RequestInvalid) met
        alle problemen en de regelnummers, de andere bestanden worden gewoon verwerkt.
        De fout heeft het pad van het bestand als TargetObject, zodat een volgende stap het
        naar de map rejected/ kan verplaatsen.

        Deze functie leest enkel: ze verplaatst en wijzigt geen bestanden. Om de inbox te
        verwerken (goede bestanden naar het archief, foute naar quarantaine) gebruik je
        Receive-ScoutRequest.
    .PARAMETER Path
        Een CSV-bestand of een map met CSV-bestanden. Standaard de inbox uit de
        configuratie (Paths.Inbox).
    .EXAMPLE
        Import-ScoutRequest

        Leest alle aanvragen uit de inbox van de configuratie.
    .EXAMPLE
        Import-ScoutRequest -Path .\examples\aanvraag-wouters.csv | Select-Object -ExpandProperty Lines

        Leest één bestand in en toont de aangevraagde artikelen.
    .EXAMPLE
        Import-ScoutRequest -ErrorVariable fouten -ErrorAction SilentlyContinue
        $fouten | ForEach-Object { "$($_.TargetObject): $($_.Exception.Message)" }

        Leest alle geldige aanvragen in en toont daarna welke bestanden geweigerd werden en waarom.
    .INPUTS
        System.String of FileInfo (bijvoorbeeld van Get-ChildItem).
    .OUTPUTS
        ScoutAutomation.Request, met de eigenschappen Branch, Activity, FileName, SourcePath,
        BranchSource (Column of FileName), Lines (ScoutAutomation.RequestLine: Branch, ItemName, Quantity, LineNumber),
        ItemCount, SubmittedAt (wanneer het bestand laatst bewaard werd) en ImportedAt.
    .LINK
        Receive-ScoutRequest
    .LINK
        Get-ScoutItem
    .LINK
        Get-ScoutBranch
    #>
    [CmdletBinding()]
    [OutputType('ScoutAutomation.Request')]
    param(
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('FullName')]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $Path
    )

    begin {
        try {
            $branches = (Read-ScoutData -Entity Branch).Items
            $catalog = (Read-ScoutData -Entity Item).Items
            $activities = (Read-ScoutData -Entity Activity).Items
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
    }

    process {
        if (-not $Path) {
            $inbox = Get-ScoutPropertyValue -InputObject $script:ScoutConfig.Paths -Name 'Inbox'
            if (-not $inbox) {
                $PSCmdlet.ThrowTerminatingError((New-ScoutErrorRecord -ErrorId 'InboxNotConfigured' -Category InvalidArgument `
                            -Message 'Er is geen inbox ingesteld. Voeg Paths.Inbox toe aan de configuratie of geef -Path op.'))
            }
            $Path = $inbox
        }

        foreach ($entry in $Path) {
            if (-not (Test-Path -LiteralPath $entry)) {
                $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'RequestPathNotFound' -Category ObjectNotFound -TargetObject $entry `
                            -Message "Het pad '$entry' bestaat niet. Controleer of de gedeelde map bereikbaar is."))
                continue
            }

            if (Test-Path -LiteralPath $entry -PathType Container) {
                $files = @(Get-ChildItem -LiteralPath $entry -Filter '*.csv' -File | Sort-Object -Property Name)
                if ($files.Count -eq 0) {
                    Write-Verbose "Geen aanvragen gevonden in '$entry'."
                }
            }
            else {
                $files = @(Get-Item -LiteralPath $entry)
            }

            foreach ($file in $files) {
                Write-Verbose "Aanvraag inlezen: '$($file.FullName)'."
                try {
                    $csv = Read-ScoutCsvFile -Path $file.FullName
                }
                catch {
                    $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'RequestUnreadable' -Category ReadError `
                                -TargetObject $file.FullName -Exception $_.Exception `
                                -Message "Het bestand '$($file.Name)' kon niet gelezen worden: $($_.Exception.Message)"))
                    continue
                }

                $result = ConvertTo-ScoutRequest -Csv $csv -Path $file.FullName `
                    -KnownBranch $branches -KnownItem $catalog -KnownActivity $activities

                if ($result.Problems.Count -gt 0) {
                    $message = "De aanvraag '$($file.Name)' is ongeldig:`n - " + ($result.Problems -join "`n - ")
                    $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'RequestInvalid' -Category InvalidData `
                                -TargetObject $file.FullName -Message $message))
                    continue
                }

                Write-Verbose "Aanvraag van '$($result.Request.Branch)' ingelezen: $($result.Request.ItemCount) artikel(en)."
                $result.Request
            }
        }
    }
}
