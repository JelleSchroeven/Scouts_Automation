# Changelog

Alle belangrijke wijzigingen aan de module `ScoutAutomation` staan in dit bestand, de nieuwste bovenaan.
De opbouw volgt [Keep a Changelog](https://keepachangelog.com/nl/1.1.0/) en de versienummers volgen [Semantic Versioning](https://semver.org/lang/nl/). Het versienummer staat ook in het modulemanifest (`src/ScoutAutomation/ScoutAutomation.psd1`).

## [Unreleased]

Part 3 of the MVP: combining the branches' requests using the highest-request rule (block B2 of the planning).

### Added

- `Merge-ScoutRequest`: combines requests using the highest-request rule. Material is shared between branches, so for each item the highest requested quantity applies instead of the sum (Wouters 6 and Jonggivers 4 shields give 6 shields).
- The highest-request rule applies per activity: every activity starts from zero, and requests without an activity form a group of their own.
- Each result (`ScoutAutomation.MergedRequestLine`) has `Activity`, `ItemName`, `Quantity` and `HighestRequestBy`, the branch that asked for the highest quantity. Results are sorted by activity and item.
- On a tie between different branches, all of them are listed in `HighestRequestBy` (alphabetically) and a warning suggests bringing more. Two requests from the same branch never count as a tie.
- If a branch sends several requests for the same activity, its newest quantity per item counts. If it is lower than before, a warning asks whether the branch is sure. An item missing from the newer request keeps its earlier quantity.
- Requests (`ScoutAutomation.Request`) have a new property `SubmittedAt`: when the file was last saved. It decides which request is the newest.
- Accepts the output of `Import-ScoutRequest` and of `Receive-ScoutRequest` directly through the pipeline. Rejected files are skipped, and an empty inbox returns no result and no error.
- 11 new Pester tests (163 tests in total): overlap, a single branch, an empty inbox, a tie, separate activities, lowered, raised and missing quantities, and `SubmittedAt`. They pass in PowerShell 7 and Windows PowerShell 5.1.

### Changed

- The module manifest's description and comments are now in English.
- README: MVP part 3 marked as done, `Merge-ScoutRequest` added to the available functions (replacing the planned name `Merge-MaterialRequests`), with usage examples, an overview of the test files, and a progress entry.

## [0.2.0] - 2026-12-20

Onderdeel 2 van de MVP: materiaalaanvragen van de takken binnenhalen via de inbox (blok B1 van de planning).

### Toegevoegd

- `Import-ScoutRequest`: leest de CSV-aanvragen van de takken in uit de inbox (`Paths.Inbox`), een map of één bestand, ook via de pipeline. Leest enkel, verplaatst niets.
- Herkenning van het scheidingsteken (`;` of `,`) en de codering (UTF-8 met of zonder BOM, Windows-1252), zodat een CSV rechtstreeks uit Excel werkt.
- Controle van elke aanvraag tegen de bestaande gegevens: verplichte kolommen, één bestaande tak per bestand, artikelen uit de catalogus zonder dubbels, gehele aantallen van 1 tot 100000 en een optionele activiteit waaraan de tak deelneemt. Alle problemen van een bestand komen samen in één melding met regelnummers.
- De tak wordt uit de bestandsnaam gehaald (`Wouters.csv`, `wouters_zomerkamp.csv`) als de kolom `Tak` ontbreekt.
- `Receive-ScoutRequest`: verwerkt de inbox. Geldige aanvragen gaan naar de map met verwerkte aanvragen (`Paths.Archive`), ongeldige naar quarantaine (`Paths.Rejected`) met een bestand `<naam>.reden.txt`. Ondersteunt `-WhatIf` en `-Confirm`.
- Verplaatste bestanden krijgen datum en uur vooraan in hun naam, zodat een nieuwe aanvraag nooit een oudere overschrijft.
- Voorbeeldaanvragen in `examples/aanvragen/` (drie geldige en één met fouten).
- 60 Pester-tests voor het inlezen en verwerken van aanvragen (149 in totaal), geslaagd in PowerShell 7 en Windows PowerShell 5.1.

### Gewijzigd

- `Initialize-ScoutDataStore` maakt nu ook de mappen voor inbox, verwerkte aanvragen en quarantaine aan als ze in de configuratie staan.
- De richtlijnentest controleert nu ook dat `Receive-*`-functies `-WhatIf` ondersteunen.

### Veiligheid en robuustheid

- Een aanvraag die nog open staat (bijvoorbeeld in Excel) blijft in de inbox en wordt bij de volgende verwerking opnieuw geprobeerd.
- Is de inbox, het archief of de quarantainemap niet bereikbaar, dan stopt `Receive-ScoutRequest` met een duidelijke fout in plaats van half te verwerken.

## [0.1.0] - 2026-12-08

Onderdeel 1 van de MVP: gegevensbeheer.

### Toegevoegd

- Module `ScoutAutomation` met manifest, `Public/` en `Private/`, één functie per bestand.
- Configuratie in JSON (`Import-ScoutConfiguration`, `Get-ScoutConfiguration`), relatieve paden worden volledige paden.
- `Initialize-ScoutDataStore` om de datamap en lege gegevensbestanden aan te maken.
- Beheer van takken, materiaalartikelen (met gewicht), voorraad en activiteiten (`Get-`, `New-`, `Set-`, `Remove-`).
- Opslag in JSON met een lockbestand, versiecontrole en atomisch schrijven.
- Voorbeeld-CSV's en `examples/Initialize-ExampleData.ps1`.
- 89 Pester-tests, geslaagd in PowerShell 7 en Windows PowerShell 5.1.
