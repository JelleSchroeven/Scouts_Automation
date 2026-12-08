# Scouts_Automation
 
Een PowerShell-automatisering voor de planning van scoutsactiviteiten en kampen. De tool verwerkt welk materiaal elke tak wil meenemen naar kamp, voegt alles samen tot één duidelijke paklijst voor de camion en maakt die lijst voor iedereen zichtbaar, zodat de leiding eenvoudig kan nakijken of alles mee is.
 
> Status: in ontwikkeling. Dit project is een schoolopdracht voor het opleidingsonderdeel System Automation & Scripting (Erasmushogeschool Brussel, 3BaTI).
 
## Inhoud
 
1. [Probleemstelling](#probleemstelling)
2. [Oplossing](#oplossing)
3. [Werking in het kort](#werking-in-het-kort)
4. [Minimum Viable Product (MVP)](#minimum-viable-product-mvp)
5. [Extra uitbreidingen (na de MVP)](#extra-uitbreidingen-na-de-mvp)
6. [Projectstructuur](#projectstructuur)
7. [Geplande functies](#geplande-functies)
8. [Vereisten](#vereisten)
9. [Installatie](#installatie)
10. [Gebruik](#gebruik)
11. [Tests](#tests)
12. [Voortgang](#voortgang)
13. [Referenties](#referenties)
14. [Auteur](#auteur)
 
## Probleemstelling
 
Binnen een scoutsgroep vraagt de voorbereiding van een kamp veel handwerk:
 
- Er is geen centraal aanvraagproces en geen gezamenlijke lijst. Elke tak (bijvoorbeeld Wouters en Jonggivers) zet zelf zijn materiaal klaar en controleert enkel zijn eigen groep.
- Materiaal dat door meerdere takken gedeeld wordt, wordt dubbel meegenomen of door niemand voorzien.
- Tekorten worden ad hoc gemeld via losse Discord-berichten, zonder vast formaat en zonder totaaloverzicht.
- De voorraad staat in verspreide bestanden die niet gesynchroniseerd zijn tussen de toestellen van de leiding.
- Het totale gewicht van de lading wordt niet gecontroleerd. Vorig jaar werd de camion overladen.
- Het proces komt elk kamp en elk weekend terug, maar is volledig manueel en foutgevoelig.
 
## Oplossing
 
Een PowerShell-module die dit proces als infrastructuurautomatisering aanpakt. PowerShell vormt de kern van het project: bestandsverwerking, validatie, geplande taken, rapportgeneratie, logging en uitrol gebeuren allemaal in PowerShell. Een eventuele webinterface of Discord-koppeling is enkel een extra bedieningslaag bovenop dezelfde engine.
 
Belangrijkste onderdelen:
 
- **Gedeelde inbox:** elke tak plaatst een aanvraagbestand (CSV) in een gedeelde map. De tool haalt die bestanden automatisch op, valideert ze en verwerkt ze in bulk. Verwerkte bestanden gaan naar `archive/`, foutieve naar `rejected/` met een duidelijke foutmelding.
- **MAX-regel:** omdat materiaal tussen takken gedeeld wordt, gebruikt de tool per artikel de hoogste aangevraagde hoeveelheid. Voorbeeld: 6 schilden voor de Wouters en 4 voor de Jonggivers geeft een gezamenlijke behoefte van 6 schilden.
- **Voorraadcontrole:** de voorraad staat centraal (JSON) en wordt beschermd met een lockmechanisme en een automatische back-up voor elke wijziging.
- **Gewichtscontrole:** elk artikel heeft een gewicht. De tool berekent het totaalgewicht van de lading en vergelijkt dit met de maximale laadcapaciteit van de camion uit de configuratie. Boven 90 procent volgt een waarschuwing, boven 100 procent de status TE ZWAAR.
- **Rapporten:** één gezamenlijke materiaallijst met afvinkkolom, een tekortenlijst (boodschappen) en een gewichtsrapport.
- **Geplande taak en uitrol:** een Scheduled Task voert de verwerking periodiek uit. Een installatiescript zet alles klaar op een nieuw toestel.
- **Dry-run, logging en tests:** `-WhatIf` toont wat er zou gebeuren zonder iets te wijzigen, alle acties worden gelogd met rotatie, en de kernlogica wordt getest met Pester.
 
## Werking in het kort
 
```
Tak plaatst CSV in inbox/
        |
        v
Geplande taak start Invoke-ScoutWorkflow
        |
        v
Inlezen en valideren  --(fout)-->  rejected/ + foutrapport
        |
        v
Aanvragen combineren (MAX-regel)
        |
        v
Voorraad controleren  -->  tekortenlijst
        |
        v
Gewicht controleren   -->  OK / WAARSCHUWING / TE ZWAAR
        |
        v
Rapporten in reports/, aanvraag naar archive/, alles gelogd in logs/
```
 
## Minimum Viable Product (MVP)
 
De MVP is geslaagd wanneer de volgende twaalf onderdelen werken:
 
| Nr | Onderdeel | Omschrijving | Status |
|---:|---|---|---|
| 1 | Gegevensbeheer | Activiteiten, takken, materiaalartikelen (met gewicht per stuk) en voorraad inlezen en beheren. Zie [docs/gegevensbeheer.md](docs/gegevensbeheer.md). | Basis klaar |
| 2 | Inbox-verwerking | Aanvraagbestanden automatisch ophalen uit een gedeelde map, valideren, verwerken en archiveren of weigeren. | Gepland |
| 3 | Aanvragen combineren | Per artikel de hoogste aangevraagde hoeveelheid gebruiken (MAX-regel). | Gepland |
| 4 | Voorraad controleren | Behoefte vergelijken met de voorraad en tekorten bepalen. | Gepland |
| 5 | Gewichtscontrole | Totaalgewicht berekenen en vergelijken met de maximale laadcapaciteit uit de configuratie, met waarschuwing bij overschrijding. | Gepland |
| 6 | Rapporten genereren | Gezamenlijke materiaallijst met afvinkkolom (per artikel de hoeveelheid en welke takken het nodig hebben), tekortenlijst en gewichtsrapport. | Gepland |
| 7 | Geplande uitvoering en uitrol | Geplande taak registreren via PowerShell en een installatiescript voor meerdere toestellen. | Gepland |
| 8 | Back-up en onderhoud | Automatische back-up van de voorraad voor elke wijziging en rotatie van oude logs en back-ups. | Gepland |
| 9 | Dry-runmodus | Acties simuleren via `-WhatIf` (`SupportsShouldProcess`) zonder gegevens op te slaan of bestanden te verplaatsen. | Deels (alle Gegevensbeheer-functies) |
| 10 | Degelijke logging | Tijdstip, logniveau (INFO, WARNING, ERROR), actie, resultaat en foutdetails. Dry-runs worden duidelijk onderscheiden. Logs worden geroteerd. | Gepland |
| 11 | Foutafhandeling en validatie | Ongeldige invoer, ontbrekende velden, onbekende artikelen en onverwachte fouten opvangen met begrijpelijke meldingen. | Deels (Gegevensbeheer) |
| 12 | Tests en documentatie | Kernfunctionaliteit testen met Pester en gebruiksinstructies voorzien. | Deels (Gegevensbeheer) |
 
### Succescriteria
 
- Aanvraagbestanden van meerdere takken worden automatisch uit de inbox opgehaald, gevalideerd en gearchiveerd of geweigerd.
- Aanvragen worden volgens de MAX-regel gecombineerd.
- Voorraad, tekorten en totaalgewicht worden correct berekend, met een waarschuwing bij een te zware lading.
- De verwerking draait automatisch via een geplande taak en kan met één script op een tweede toestel geïnstalleerd worden.
- Een dry-run toont wat er zou gebeuren zonder iets te wijzigen.
- Acties, fouten en dry-runs zijn terug te vinden in de logs.
- De belangrijkste scenario's zijn gedekt door Pester-tests.
 
## Extra uitbreidingen (na de MVP)
 
Deze onderdelen worden pas aangepakt wanneer de volledige MVP werkt:
 
- Discord-webhook voor meldingen (alle takken hebben ingediend, materiaal ontbreekt, camion te zwaar), aangestuurd vanuit PowerShell met `Invoke-RestMethod`.
- Webinterface of Discord-bot om aanvragen in te dienen.
- HTML-overzicht als extra rapportformaat.
- SQLite als alternatieve gegevensopslag (beter bestand tegen gelijktijdige schrijfacties).
- CI/CD via GitHub Actions om de Pester-tests automatisch uit te voeren.
- `FileSystemWatcher` als alternatief voor de geplande taak, zodat nieuwe aanvragen direct verwerkt worden.
 
## Projectstructuur
 
Mappenstructuur (de mappen met een * worden later door de tool zelf aangemaakt en staan in `.gitignore`):

```
Scouts_Automation/
  src/ScoutAutomation/
    ScoutAutomation.psd1   modulemanifest (versie, compatibiliteit, lijst van publieke functies)
    ScoutAutomation.psm1   laadt Private/ en Public/ en de standaardconfiguratie
    Public/                functies voor de gebruiker, één functie per bestand
    Private/               interne hulpfuncties (opslag, lock, conversies, fouten)
  config/                  instellingen (paden, capaciteit camion, drempels, lock-timeout)
  data/                    takken, catalogus, voorraad en activiteiten (JSON, niet in git)
  examples/                voorbeeld-CSV's en een script om ze in te lezen
  tests/                   Pester-tests
  docs/                    analyse, design en uitleg per onderdeel
  inbox/ *                 nieuwe aanvragen van de takken
  archive/ *               verwerkte aanvragen
  rejected/ *              ongeldige aanvragen met foutrapport
  reports/ *               gegenereerde rapporten
  backups/ *               voorraadback-ups
  logs/ *                  logbestanden
```

**Waarom Public en Private?** Enkel de functies in `Public/` worden geëxporteerd (expliciet opgesomd in het manifest) en vormen de vaste "interface" voor de gebruiker. De hulpfuncties in `Private/` zijn enkel binnen de module bereikbaar. Zo kan de interne werking (bijvoorbeeld de opslag van JSON naar SQLite) veranderen zonder dat scripts van gebruikers breken. Eén functie per bestand houdt de code overzichtelijk en maakt wijzigingen in git makkelijk te volgen.

**Waarom staat `data/*.json` in `.gitignore`?** Dat zijn de echte gegevens van de scoutsgroep, die tijdens het gebruik veranderen (net als logs en back-ups). Enkel `data/.gitkeep` zit in git, zodat de map bestaat. Na een nieuwe clone maakt `Initialize-ScoutDataStore` de lege bestanden aan. Voorbeelddata staat in `examples/`.

### Gegevensformaten
 
| Gegevens | Formaat | Reden |
|---|---|---|
| Aanvragen van de takken | CSV | Leiders kunnen die zelf in Excel maken, eenvoudig in te lezen met `Import-Csv`. |
| Configuratie | JSON | Geneste instellingen, eenvoudig te valideren met `ConvertFrom-Json`. |
| Catalogus en voorraad | JSON | Centrale opslag met lock en back-up. |
 
## Geplande functies

### Beschikbaar: Gegevensbeheer

| Functie | Doel |
|---|---|
| `Import-ScoutConfiguration`, `Get-ScoutConfiguration` | Configuratie laden, valideren en tonen |
| `Initialize-ScoutDataStore` | Datamap en lege gegevensbestanden aanmaken (overschrijft nooit) |
| `Get-`, `New-`, `Set-`, `Remove-ScoutBranch` | Takken beheren |
| `Get-`, `New-`, `Set-`, `Remove-ScoutItem` | Materiaalartikelen met gewicht per stuk beheren |
| `Get-ScoutStock`, `Set-ScoutStock` | Voorraad opvragen, instellen (`-Quantity`) of aanpassen (`-Adjustment`) |
| `Get-`, `New-`, `Set-`, `Remove-ScoutActivity` | Activiteiten (kampen, weekends) met deelnemende takken beheren |

Elke functie heeft help: `Get-Help New-ScoutItem -Full`. Alle ontwerpkeuzes staan in [docs/gegevensbeheer.md](docs/gegevensbeheer.md).

### Nog te bouwen
 
Alle functies volgen de Verb-Noun-conventie met goedgekeurde PowerShell-verbs, `[CmdletBinding()]`, parametervalidatie en comment-based help.
 
| Functie | Doel |
|---|---|
| `Import-MaterialRequest` | Aanvraagbestand inlezen |
| `Test-MaterialRequest` | Aanvraag valideren (kolommen, getallen, bekende artikelen) |
| `Merge-MaterialRequests` | Aanvragen combineren volgens de MAX-regel |
| `Test-MaterialAvailability` | Behoefte vergelijken met de voorraad |
| `Test-LoadWeight` | Totaalgewicht controleren tegen de laadcapaciteit |
| `New-ShoppingList` | Tekortenlijst genereren |
| `Export-ActivityReport` | Gezamenlijke materiaallijst en gewichtsrapport exporteren |
| `Backup-ScoutStock` | Back-up van de voorraad maken |
| `Remove-OldScoutFiles` | Oude logs en back-ups opruimen |
| `Write-ScoutLog` | Centrale logging |
| `Register-ScoutScheduledTask` | Geplande taak registreren |
| `Install-ScoutAutomation` | Module, configuratie en geplande taak installeren op een toestel |
| `Invoke-ScoutWorkflow` | Volledige verwerking uitvoeren, met ondersteuning voor `-WhatIf` |
 
## Vereisten
 
- Windows PowerShell 5.1 of PowerShell 7 (de module is getest in beide)
- Pester 5 of hoger voor de tests (Windows PowerShell bevat standaard Pester 3.4, die volstaat niet)
- Toegang tot een gedeelde map (SMB-share of gesynchroniseerde cloudmap) voor de inbox en de voorraad
 
## Installatie
 
```powershell
# Voorlopige voorbeeldaanroep, kan nog wijzigen
git clone https://github.com/JelleSchroeven/Scouts_Automation.git
cd Scouts_Automation
# .\Install-ScoutAutomation.ps1 -SharePath '\\server\scouts'
```
 
## Gebruik
 
### Aanvraag indienen (voor de takken)
 
Plaats een CSV-bestand in de map `inbox/`. Het definitieve formaat volgt; een voorlopig voorbeeld:
 
```csv
Tak,Artikel,Aantal
Wouters,Schild,6
Wouters,Tent 6p,4
```
 
### Gegevens beheren (voor de beheerder)

Zet het pad tussen aanhalingstekens, want het bevat spaties:

```powershell
cd "C:\pad\naar\Scouts_Automation"
Import-Module .\src\ScoutAutomation\ScoutAutomation.psd1

# Opslag aanmaken en voorbeeldgegevens inlezen (eerst kijken met -WhatIf)
.\examples\Initialize-ExampleData.ps1 -WhatIf
.\examples\Initialize-ExampleData.ps1

# Of zelf gegevens inlezen uit Excel (Belgische Excel bewaart CSV met ';')
Import-Csv .\examples\takken.csv -Delimiter ';' | New-ScoutBranch
Import-Csv .\examples\catalogus.csv -Delimiter ';' | New-ScoutItem
Import-Csv .\examples\voorraad.csv -Delimiter ';' | Set-ScoutStock

# Dagelijks gebruik
New-ScoutActivity -Name 'Zomerkamp 2027' -StartDate 2027-07-21 -EndDate 2027-07-31 -Branch 'Wouters', 'Jonggivers'
Set-ScoutStock -ItemName 'Tent 6p' -Adjustment -1 -PassThru
Get-ScoutStock -IncludeMissing | Where-Object Quantity -eq 0
```

### Verwerking starten (voor de beheerder)
 
```powershell
# Simulatie zonder wijzigingen
Invoke-ScoutWorkflow -WhatIf
 
# Echte verwerking
Invoke-ScoutWorkflow
```
 
## Tests
 
De tests gebruiken Pester 5 en werken in een tijdelijke map (`TestDrive`), zodat de echte gegevens in `data/` nooit aangeraakt worden.

```powershell
# Eenmalig: Pester 5 installeren (nodig in Windows PowerShell 5.1)
Install-Module Pester -MinimumVersion 5.5 -Scope CurrentUser -Force -SkipPublisherCheck

# Tests uitvoeren (in pwsh of powershell)
Import-Module Pester -MinimumVersion 5.0
Invoke-Pester -Path .\tests -Output Detailed

# Statische codecontrole
Invoke-ScriptAnalyzer -Path .\src -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
```

## Voortgang

### 8 december 2026: basis Gegevensbeheer (MVP 1)

- Module `ScoutAutomation` opgezet met manifest, `Public/` en `Private/`, volgens de *Strongly Encouraged Development Guidelines* van Microsoft: goedgekeurde werkwoorden, enkelvoudige namen met prefix `Scout`, `[CmdletBinding()]`, `SupportsShouldProcess` (`-WhatIf`, `-Confirm`), parametervalidatie, pipeline-ondersteuning, `-PassThru`, foutmeldingen met vaste foutcodes en comment-based help.
- Beheer van takken, materiaalartikelen (met gewicht), voorraad en activiteiten, met controles op samenhang (geen voorraad voor een onbekend artikel, geen tak verwijderen die nog aan een activiteit gekoppeld is).
- Opslag in JSON met een lockbestand tegen gelijktijdig schrijven, een versiecontrole zodat wijzigingen van een andere leider niet stil overschreven worden, en atomisch schrijven (eerst een tijdelijk bestand, dan in één stap vervangen).
- Configuratie in `config/ScoutAutomation.config.json`, relatieve paden worden omgezet naar volledige paden.
- Voorbeeld-CSV's en `examples/Initialize-ExampleData.ps1` om snel gegevens in te laden.
- 89 Pester-tests, getest in PowerShell 7 en Windows PowerShell 5.1. PSScriptAnalyzer geeft geen meldingen.
- `data/*.json` uit versiebeheer gehaald (`.gitignore`), `data/.gitkeep` toegevoegd.
- Uitleg van alle keuzes in [docs/gegevensbeheer.md](docs/gegevensbeheer.md).
 
## Referenties
 
Externe bronnen (geraadpleegd op: in te vullen voor indiening):
 
- Microsoft. *Register-ScheduledTask*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/scheduledtasks/register-scheduledtask
- Microsoft. *Everything you wanted to know about ShouldProcess*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/scripting/learn/deep-dives/everything-about-shouldprocess
- Microsoft. *Strongly Encouraged Development Guidelines*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/scripting/developer/cmdlet/strongly-encouraged-development-guidelines
- Microsoft. *about_Functions_Advanced_Parameters*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_functions_advanced_parameters
- Microsoft. *about_Comment_Based_Help*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_comment_based_help
- Microsoft. *Approved verbs for PowerShell commands*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/scripting/developer/cmdlet/approved-verbs-for-windows-powershell-commands
- Microsoft. *ConvertFrom-Json*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/convertfrom-json
- Microsoft. *Import-Csv*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/import-csv
- Pester. *Quick Start*. https://pester.dev/docs/quick-start
- PowerShell. *PSScriptAnalyzer*. https://github.com/PowerShell/PSScriptAnalyzer
- PoshCode. *The PowerShell Best Practices and Style Guide*. https://poshcode.gitbook.io/powershell-practice-and-style
- SQLite. *Appropriate Uses For SQLite*. https://www.sqlite.org/whentouse.html
- Discord. *Webhook resource*. Discord Developer Documentation. https://discord.com/developers/docs/resources/webhook
 
Gebruik van AI: bij de opmaak van deze documentatie werd AI-ondersteuning (Claude, Anthropic) gebruikt. De inhoud is gebaseerd op het eigen projectvoorstel en werd door de auteur nagekeken.
 
## Auteur
 
Jelle Schroeven, 3BaTI
Erasmushogeschool Brussel, Toegepaste Informatica
 
