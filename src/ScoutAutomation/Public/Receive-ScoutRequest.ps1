function Receive-ScoutRequest {
    <#
    .SYNOPSIS
        Verwerkt de inbox: goede aanvragen naar het archief, foute naar quarantaine.
    .DESCRIPTION
        Haalt alle CSV-bestanden uit de inbox (Paths.Inbox) en controleert ze zoals
        Import-ScoutRequest. Daarna:
          - een geldige aanvraag wordt verplaatst naar de map met verwerkte aanvragen
            (Paths.Archive),
          - een ongeldige aanvraag wordt verplaatst naar quarantaine (Paths.Rejected),
            samen met een tekstbestand '<naam>.reden.txt' dat precies zegt wat er mis is,
            zodat de leider het kan verbeteren en opnieuw in de inbox zetten.
        De verplaatste bestanden krijgen de datum en het uur van verwerking vooraan in
        hun naam (20261221-093000_wouters.csv), zodat een nieuwe versie van dezelfde tak
        nooit een oudere overschrijft.

        Een bestand dat nog open staat (bijvoorbeeld in Excel) blijft in de inbox staan en
        wordt bij de volgende uitvoering opnieuw geprobeerd. Is de inbox niet bereikbaar
        (gedeelde map offline), dan stopt de functie met een fout in plaats van half te
        verwerken.

        Met -WhatIf wordt niets verplaatst of aangemaakt: je ziet enkel wat er zou gebeuren.

        Voor elk verplaatst bestand komt er één resultaat terug, ook voor geweigerde
        bestanden. De geldige aanvragen zelf zitten in de eigenschap Request.
    .EXAMPLE
        Receive-ScoutRequest -WhatIf

        Toont welke aanvragen verwerkt en welke in quarantaine gezet zouden worden.
    .EXAMPLE
        Receive-ScoutRequest | Format-Table FileName, Status, Branch, Reason

        Verwerkt de inbox en toont per bestand of het verwerkt of geweigerd werd en waarom.
    .EXAMPLE
        $aanvragen = Receive-ScoutRequest | Where-Object Status -eq 'Processed' | ForEach-Object Request

        Verwerkt de inbox en bewaart de geldige aanvragen voor de volgende stap (highest-request rule).
    .INPUTS
        Geen.
    .OUTPUTS
        ScoutAutomation.InboxResult: FileName, Status (Processed of Rejected), Branch,
        Destination (nieuwe plaats van het bestand), Reason (leeg of de problemen) en
        Request (de aanvraag, enkel bij Processed).
    .LINK
        Import-ScoutRequest
    .LINK
        Initialize-ScoutDataStore
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType('ScoutAutomation.InboxResult')]
    param()

    # Alle drie de mappen moeten ingesteld zijn en bestaan.
    $folders = @{}
    foreach ($folderKey in 'Inbox', 'Archive', 'Rejected') {
        $folderPath = $null
        if ($null -ne $script:ScoutConfig) {
            $folderPath = Get-ScoutPropertyValue -InputObject $script:ScoutConfig.Paths -Name $folderKey
        }
        if (-not $folderPath) {
            $PSCmdlet.ThrowTerminatingError((New-ScoutErrorRecord -ErrorId 'FolderNotConfigured' -Category InvalidArgument `
                        -TargetObject $folderKey -Message "Paths.$folderKey ontbreekt in de configuratie. Stel inbox, archief en quarantaine in."))
        }
        if (-not (Test-Path -LiteralPath $folderPath -PathType Container)) {
            $PSCmdlet.ThrowTerminatingError((New-ScoutErrorRecord -ErrorId 'FolderNotFound' -Category ObjectNotFound `
                        -TargetObject $folderPath `
                        -Message "De map '$folderPath' (Paths.$folderKey) is niet bereikbaar. Controleer de verbinding met de gedeelde map of voer Initialize-ScoutDataStore uit. Er werd niets verwerkt."))
        }
        $folders[$folderKey] = $folderPath
    }

    try {
        $branches = (Read-ScoutData -Entity Branch).Items
        $catalog = (Read-ScoutData -Entity Item).Items
        $activities = (Read-ScoutData -Entity Activity).Items
    }
    catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }

    $files = @(Get-ChildItem -LiteralPath $folders.Inbox -Filter '*.csv' -File | Sort-Object -Property Name)
    if ($files.Count -eq 0) {
        Write-Verbose "Geen aanvragen in '$($folders.Inbox)'."
        return
    }

    # Eén tijdstempel voor de hele uitvoering: alles wat samen verwerkt werd, hoort bij elkaar.
    $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss', [System.Globalization.CultureInfo]::InvariantCulture)

    foreach ($file in $files) {
        try {
            $csv = Read-ScoutCsvFile -Path $file.FullName
        }
        catch [System.IO.IOException] {
            Write-Warning "De aanvraag '$($file.Name)' is in gebruik (staat ze nog open in Excel?) en blijft in de inbox tot de volgende verwerking."
            continue
        }

        $result = ConvertTo-ScoutRequest -Csv $csv -Path $file.FullName `
            -KnownBranch $branches -KnownItem $catalog -KnownActivity $activities
        $isValid = $result.Problems.Count -eq 0

        if ($isValid) {
            $targetFolder = $folders.Archive
            $action = "Aanvraag van $($result.Request.Branch) verwerken en verplaatsen naar '$targetFolder'"
        }
        else {
            $targetFolder = $folders.Rejected
            $action = "Ongeldige aanvraag in quarantaine zetten in '$targetFolder' ($($result.Problems.Count) probleem/problemen)"
        }

        if (-not $PSCmdlet.ShouldProcess($file.Name, $action)) {
            continue
        }

        # Unieke doelnaam: tijdstempel vooraan, volgnummer als die naam al bestaat.
        $targetName = "${stamp}_$($file.Name)"
        $counter = 1
        while (Test-Path -LiteralPath (Join-Path -Path $targetFolder -ChildPath $targetName)) {
            $counter++
            $targetName = "${stamp}_${counter}_$($file.Name)"
        }
        $targetPath = Join-Path -Path $targetFolder -ChildPath $targetName

        # .NET in plaats van Move-Item: de beslissing is al genomen via ShouldProcess hierboven.
        try {
            [System.IO.File]::Move($file.FullName, $targetPath)
        }
        catch {
            Write-Warning "De aanvraag '$($file.Name)' kon niet verplaatst worden en blijft in de inbox: $($_.Exception.Message)"
            continue
        }

        $reason = ''
        if (-not $isValid) {
            $reason = $result.Problems -join [Environment]::NewLine
            $reasonLines = [System.Collections.Generic.List[string]]::new()
            $reasonLines.Add("Aanvraag: $($file.Name)")
            $reasonLines.Add("Geweigerd op: $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture))")
            $reasonLines.Add('')
            $reasonLines.Add('Wat moet er aangepast worden:')
            foreach ($problem in $result.Problems) {
                $reasonLines.Add(" - $problem")
            }
            $reasonLines.Add('')
            $reasonLines.Add('Verbeter het bestand en zet het opnieuw in de inbox.')
            $reasonText = $reasonLines -join [Environment]::NewLine
            $reasonPath = "$targetPath.reden.txt"
            try {
                # UTF-8 met BOM, zodat Kladblok en Windows PowerShell 5.1 de accenten goed tonen.
                [System.IO.File]::WriteAllText($reasonPath, $reasonText, [System.Text.UTF8Encoding]::new($true))
            }
            catch {
                Write-Warning "Het redenbestand '$reasonPath' kon niet aangemaakt worden: $($_.Exception.Message)"
            }
            Write-Warning "De aanvraag '$($file.Name)' staat in quarantaine: $($result.Problems -join ' | ')"
        }
        else {
            Write-Verbose "Aanvraag '$($file.Name)' van $($result.Request.Branch) verwerkt, verplaatst naar '$targetPath'."
            $result.Request.SourcePath = $targetPath
        }

        $status = 'Rejected'
        $branch = ''
        if ($isValid) {
            $status = 'Processed'
            $branch = $result.Request.Branch
        }
        [pscustomobject]@{
            PSTypeName  = 'ScoutAutomation.InboxResult'
            FileName    = $file.Name
            Status      = $status
            Branch      = $branch
            Destination = $targetPath
            Reason      = $reason
            Request     = $result.Request
        }
    }
}
