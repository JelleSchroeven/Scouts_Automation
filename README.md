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
12. [Referenties](#referenties)
13. [Auteur](#auteur)
 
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
| 1 | Gegevensbeheer | Activiteiten, takken, materiaalartikelen (met gewicht per stuk) en voorraad inlezen en beheren. | Gepland |
| 2 | Inbox-verwerking | Aanvraagbestanden automatisch ophalen uit een gedeelde map, valideren, verwerken en archiveren of weigeren. | Gepland |
| 3 | Aanvragen combineren | Per artikel de hoogste aangevraagde hoeveelheid gebruiken (MAX-regel). | Gepland |
| 4 | Voorraad controleren | Behoefte vergelijken met de voorraad en tekorten bepalen. | Gepland |
| 5 | Gewichtscontrole | Totaalgewicht berekenen en vergelijken met de maximale laadcapaciteit uit de configuratie, met waarschuwing bij overschrijding. | Gepland |
| 6 | Rapporten genereren | Gezamenlijke materiaallijst met afvinkkolom (per artikel de hoeveelheid en welke takken het nodig hebben), tekortenlijst en gewichtsrapport. | Gepland |
| 7 | Geplande uitvoering en uitrol | Geplande taak registreren via PowerShell en een installatiescript voor meerdere toestellen. | Gepland |
| 8 | Back-up en onderhoud | Automatische back-up van de voorraad voor elke wijziging en rotatie van oude logs en back-ups. | Gepland |
| 9 | Dry-runmodus | Acties simuleren via `-WhatIf` (`SupportsShouldProcess`) zonder gegevens op te slaan of bestanden te verplaatsen. | Gepland |
| 10 | Degelijke logging | Tijdstip, logniveau (INFO, WARNING, ERROR), actie, resultaat en foutdetails. Dry-runs worden duidelijk onderscheiden. Logs worden geroteerd. | Gepland |
| 11 | Foutafhandeling en validatie | Ongeldige invoer, ontbrekende velden, onbekende artikelen en onverwachte fouten opvangen met begrijpelijke meldingen. | Gepland |
| 12 | Tests en documentatie | Kernfunctionaliteit testen met Pester en gebruiksinstructies voorzien. | Gepland |
 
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
 
Geplande mappenstructuur (kan nog wijzigen tijdens de ontwikkeling):
 
```
Scouts_Automation/
  src/            PowerShell-module met Public- en Private-functies
  config/         instellingen (paden, capaciteit camion, drempels)
  data/           catalogus en voorraad
  inbox/          nieuwe aanvragen van de takken
  archive/        verwerkte aanvragen
  rejected/       ongeldige aanvragen met foutrapport
  reports/        gegenereerde rapporten
  backups/        voorraadback-ups
  logs/           logbestanden
  tests/          Pester-tests
  docs/           analyse, design en gebruiksinstructies
```
 
### Gegevensformaten
 
| Gegevens | Formaat | Reden |
|---|---|---|
| Aanvragen van de takken | CSV | Leiders kunnen die zelf in Excel maken, eenvoudig in te lezen met `Import-Csv`. |
| Configuratie | JSON | Geneste instellingen, eenvoudig te valideren met `ConvertFrom-Json`. |
| Catalogus en voorraad | JSON | Centrale opslag met lock en back-up. |
 
## Geplande functies
 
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
 
- Windows met PowerShell (exacte minimumversie nog te bepalen)
- Pester-module voor de tests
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
 
### Verwerking starten (voor de beheerder)
 
```powershell
# Simulatie zonder wijzigingen
Invoke-ScoutWorkflow -WhatIf
 
# Echte verwerking
Invoke-ScoutWorkflow
```
 
## Tests
 
Geplande testscenario's: MAX-regel (6 en 4 geeft 6), voorraadtekorten, gewicht onder, op en boven de limiet, ongeldige aanvragen, een lege inbox, de dry-run (geen bestanden verplaatst en geen voorraad gewijzigd) en logrotatie.
 
```powershell
Invoke-Pester -Path .\tests
```
 
## Referenties
 
Externe bronnen (geraadpleegd op: in te vullen voor indiening):
 
- Microsoft. *Register-ScheduledTask*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/scheduledtasks/register-scheduledtask
- Microsoft. *Everything you wanted to know about ShouldProcess*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/scripting/learn/deep-dives/everything-about-shouldprocess
- Microsoft. *Approved verbs for PowerShell commands*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/scripting/developer/cmdlet/approved-verbs-for-windows-powershell-commands
- Microsoft. *ConvertFrom-Json*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/convertfrom-json
- Microsoft. *Import-Csv*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/import-csv
- Pester. *Quick Start*. https://pester.dev/docs/quick-start
- PoshCode. *The PowerShell Best Practices and Style Guide*. https://poshcode.gitbook.io/powershell-practice-and-style
- SQLite. *Appropriate Uses For SQLite*. https://www.sqlite.org/whentouse.html
- Discord. *Webhook resource*. Discord Developer Documentation. https://discord.com/developers/docs/resources/webhook
 
Gebruik van AI: bij de opmaak van deze documentatie werd AI-ondersteuning (Claude, Anthropic) gebruikt. De inhoud is gebaseerd op het eigen projectvoorstel en werd door de auteur nagekeken.
 
## Auteur
 
Jelle Schroeven, 3BaTI
Erasmushogeschool Brussel, Toegepaste Informatica
 
