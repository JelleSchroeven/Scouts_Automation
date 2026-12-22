# Gegevensbeheer (MVP 1)

Dit document beschrijft het onderdeel Gegevensbeheer van de module `ScoutAutomation`: welke gegevens er beheerd worden, hoe ze opgeslagen worden, welke functies er zijn en waarom ze zo gebouwd zijn.

## 1. Scope

Volgens het projectvoorstel (MVP 1): *activiteiten, takken, materiaalartikelen (met gewicht per stuk) en voorraad inlezen en beheren.*

| Gegevens | Bestand | Sleutel | Velden |
|---|---|---|---|
| Takken | `data/branches.json` | `Name` | `Name`, `Description` |
| Materiaalartikelen (catalogus) | `data/catalog.json` | `Name` | `Name`, `Category`, `WeightKg`, `Unit` |
| Voorraad | `data/stock.json` | `ItemName` | `ItemName`, `Quantity`, `LastUpdated` |
| Activiteiten | `data/activities.json` | `Name` | `Name`, `StartDate`, `EndDate`, `Location`, `Branches` |

Niet in dit onderdeel (komt in latere onderdelen): het inlezen van aanvraagbestanden uit de inbox, de highest-request rule, de gewichtscontrole, back-ups voor elke voorraadwijziging en de centrale logging (`Write-ScoutLog`). De opslaglaag is wel al zo gebouwd dat die onderdelen erop kunnen verder bouwen.

## 2. Mappenstructuur

```
src/ScoutAutomation/
  ScoutAutomation.psd1     modulemanifest (versie, exports, compatibiliteit)
  ScoutAutomation.psm1     laadt Private/ en Public/, laadt de standaardconfiguratie
  Public/                  geëxporteerde functies, één functie per bestand
  Private/                 interne hulpfuncties (opslag, lock, conversies, fouten)
config/ScoutAutomation.config.json
data/                      JSON-bestanden met de gegevens (niet in git, zie .gitignore)
examples/                  voorbeeld-CSV's en een script om ze in te lezen
tests/                     Pester-tests
PSScriptAnalyzerSettings.psd1
```

## 3. Functies

| Functie | Doel |
|---|---|
| `Import-ScoutConfiguration` | Configuratie laden en valideren, relatieve paden omzetten naar volledige paden |
| `Get-ScoutConfiguration` | Actieve configuratie tonen |
| `Initialize-ScoutDataStore` | Datamap en lege gegevensbestanden aanmaken (overschrijft nooit) |
| `Get-/New-/Set-/Remove-ScoutBranch` | Takken beheren |
| `Get-/New-/Set-/Remove-ScoutItem` | Materiaalartikelen in de catalogus beheren |
| `Get-ScoutStock`, `Set-ScoutStock` | Voorraad opvragen, instellen (`-Quantity`) of aanpassen (`-Adjustment`) |
| `Get-/New-/Set-/Remove-ScoutActivity` | Activiteiten (kampen, weekends) beheren |

Elke functie heeft comment-based help: `Get-Help New-ScoutItem -Full`.

De bestanden in `data/` staan in `.gitignore`: het zijn de echte gegevens van de scoutsgroep (runtime-data, net als `logs/` en `backups/`). Enkel `data/.gitkeep` zit in git, zodat de map bestaat. Na een nieuwe clone maakt `Initialize-ScoutDataStore` de lege bestanden aan. Voorbeelddata staat in `examples/`.

### Snel aan de slag

```powershell
Import-Module .\src\ScoutAutomation\ScoutAutomation.psd1

# Voorbeeldgegevens inlezen (eerst kijken wat er zou gebeuren)
.\examples\Initialize-ExampleData.ps1 -WhatIf
.\examples\Initialize-ExampleData.ps1

# Een catalogus uit Excel inlezen (Belgische Excel bewaart CSV met ';')
Import-Csv .\examples\catalogus.csv -Delimiter ';' | New-ScoutItem

# Voorraad aanpassen na een aankoop en het resultaat tonen
Set-ScoutStock -ItemName 'Tent 6p' -Adjustment 2 -PassThru

# Alles wat niet in voorraad is
Get-ScoutStock -IncludeMissing | Where-Object Quantity -eq 0
```

## 4. Toegepaste richtlijnen

Gebaseerd op de *Strongly Encouraged Development Guidelines* van Microsoft en de PowerShell Practice and Style Guide.

| Richtlijn | Toepassing |
|---|---|
| Goedgekeurde werkwoorden | Enkel `Get`, `New`, `Set`, `Remove`, `Import`, `Initialize` (publiek) en `Read`, `Save`, `Lock`, `Resolve`, `ConvertTo` (intern). Een Pester-test controleert dit voor elke publieke functie. |
| Enkelvoudige zelfstandige naamwoorden | `ScoutItem`, niet `ScoutItems`. |
| Prefix op het zelfstandig naamwoord | Alles begint met `Scout`, zodat er geen botsing is met andere modules (bv. `Get-Item` bestaat al). |
| `[CmdletBinding()]` | Op elke functie, zodat `-Verbose`, `-ErrorAction` en de andere common parameters werken. |
| `SupportsShouldProcess` | Op elke functie die iets wijzigt (`New`, `Set`, `Remove`, `Initialize`). `-WhatIf` toont wat er zou gebeuren, `-Confirm` vraagt bevestiging. `ConfirmImpact` is `Low` voor toevoegen en `Medium` voor wijzigen of verwijderen. |
| Parametervalidatie | `ValidateNotNullOrEmpty`, `ValidateLength`, `ValidateRange` (gewicht 0 tot 10000 kg, voorraad nooit negatief), `ValidateSet` voor interne parameters. |
| Pipeline-ondersteuning | `ValueFromPipelineByPropertyName` met Nederlandse aliassen (`Artikel`, `GewichtKg`, `Aantal`, ...), zodat `Import-Csv ... | New-ScoutItem` rechtstreeks werkt. `begin`/`process`/`end`: één keer lezen, per object verwerken, één keer opslaan. |
| `-PassThru` | `Set-*` geeft standaard niets terug, met `-PassThru` het gewijzigde object. `New-*` geeft altijd het nieuwe object terug. |
| Fouten | Niet-blokkerend met `$PSCmdlet.WriteError()` (één fout artikel stopt de rest van de pipeline niet), blokkerend met `$PSCmdlet.ThrowTerminatingError()` (configuratie of opslag onbruikbaar). Elke fout heeft een vaste `ErrorId` (bv. `ItemNotFound`, `StockNegative`) waarop scripts en tests kunnen reageren. |
| Wildcards | `Get-*` ondersteunt `*` en `?` (`[SupportsWildcards()]`). Een exacte naam die niet bestaat geeft een fout, een zoekpatroon zonder resultaat niet. |
| `OutputType` en `PSTypeName` | Elke functie declareert wat ze teruggeeft. Objecten hebben een typenaam zoals `ScoutAutomation.Item`. |
| Comment-based help | `.SYNOPSIS`, `.DESCRIPTION`, `.PARAMETER`, `.EXAMPLE`, `.INPUTS`, `.OUTPUTS`, `.LINK`. |
| Expliciete exports | `FunctionsToExport` in het manifest somt alle functies op, geen wildcards. |

## 5. Ontwerpkeuzes in de opslaglaag

Alle lees- en schrijfacties gaan via twee interne functies: `Read-ScoutData` en `Save-ScoutData`. Publieke functies raken de bestanden nooit rechtstreeks aan. Wie later SQLite wil gebruiken (uitbreiding), moet enkel deze twee functies aanpassen.

**Lock (`Lock-ScoutDataFile`).** Voor het schrijven wordt `<bestand>.lock` geopend met `FileShare.None`. Zolang die open is, kan geen ander proces (ook niet op een ander toestel via de gedeelde map) schrijven. Bezet? Dan wordt opnieuw geprobeerd tot `Storage.LockTimeoutSeconds` uit de configuratie. Omdat het besturingssysteem de lock vrijgeeft als het proces crasht, blijft er nooit een verweesde lock achter.

**Versiecontrole (optimistic concurrency).** `Read-ScoutData` onthoudt een SHA256-hash van het bestand. `Save-ScoutData` vergelijkt die hash onder de lock opnieuw. Is het bestand intussen door iemand anders gewijzigd, dan wordt er niet geschreven (`DataFileChanged`) in plaats van stil de wijzigingen van de andere leider te overschrijven.

**Atomisch schrijven.** Eerst naar `<bestand>.tmp`, daarna in één stap vervangen met `[System.IO.File]::Replace()`. Een crash tijdens het schrijven laat dus nooit een half JSON-bestand achter.

**Waarom .NET in plaats van `Move-Item` of `Set-Content`?** Cmdlets in een functie nemen `-WhatIf` en `-Confirm` van de aanroeper over. Met `-Confirm` zou de gebruiker dan twee keer een vraag krijgen. De publieke functie beslist via `ShouldProcess` of er opgeslagen wordt, de opslaglaag voert enkel uit.

**Windows PowerShell 5.1 en PowerShell 7.** De module moet op beide werken (`CompatiblePSEditions`), want 5.1 staat standaard op elk Windows-toestel van de leiding. Aandachtspunten die in de code opgevangen worden:

- `ConvertFrom-Json` geeft in 5.1 een array als één object door, daarom `foreach` in plaats van de pipeline.
- `ConvertTo-Json -InputObject @(...)` zodat één element toch als JSON-array bewaard wordt.
- Datums worden als ISO-tekst (`yyyy-MM-dd`) bewaard en met de invariante cultuur ingelezen, zodat Belgische en Amerikaanse instellingen hetzelfde resultaat geven.
- Bestanden zijn UTF-8 met BOM, anders leest 5.1 letters zoals é en ü verkeerd in.
- `[NullString]::Value` in plaats van `$null` bij `File.Replace()`: PowerShell maakt van `$null` een lege string bij een .NET-parameter van het type `string`.

**Referentiële integriteit.** Voorraad kan enkel voor een bestaand artikel. Een artikel met voorraad wordt enkel met `-Force` verwijderd (samen met de voorraad). Een tak die aan een activiteit gekoppeld is, kan niet verwijderd worden. Namen worden hoofdletterongevoelig vergeleken en altijd in de schrijfwijze uit de catalogus of takkenlijst bewaard.

## 6. Tests en codecontrole

```powershell
# Pester 5 installeren (eenmalig)
Install-Module Pester -MinimumVersion 5.5 -Scope CurrentUser -Force -SkipPublisherCheck

# Tests uitvoeren
Invoke-Pester -Path .\tests -Output Detailed

# Statische codecontrole
Install-Module PSScriptAnalyzer -Scope CurrentUser
Invoke-ScriptAnalyzer -Path .\src -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
```

De tests werken in `TestDrive` (een tijdelijke map van Pester) en raken de echte `data/` nooit aan. Ze dekken: configuratie (geldig, ontbrekend, ongeldig), aanmaken van de opslag en `-WhatIf`, alle CRUD-functies, CSV-import via de pipeline, dubbele namen, validatie (negatief gewicht, negatieve voorraad, einddatum voor startdatum, onbekende tak of artikel), referentiële integriteit, de lock-timeout, de versiecontrole, kapotte JSON-bestanden, en dat elke publieke functie een goedgekeurd werkwoord, help met voorbeeld en `-WhatIf` (indien wijzigend) heeft.

## 7. Aanbevelingen voor de volgende onderdelen

- De geplande namen `Merge-MaterialRequests` en `Remove-OldScoutFiles` gebruiken een meervoud, wat tegen de richtlijn voor enkelvoudige zelfstandige naamwoorden ingaat. Voorstel: `Merge-ScoutRequest` en `Remove-ScoutExpiredFile`. Gebruik ook bij de andere geplande functies het prefix `Scout` (`Import-ScoutRequest`, `Test-ScoutRequest`, `Test-ScoutLoadWeight`, ...).
- `Backup-ScoutStock` kan in `Set-ScoutStock` (in het `end`-blok, vlak voor `Save-ScoutData`) aangeroepen worden.
- `Write-ScoutLog` kan de `Write-Verbose`-meldingen en de foutcodes (`ErrorId`) overnemen.

## 8. Bronnen

Geraadpleegd op 8 december 2026.

- Microsoft. *Strongly Encouraged Development Guidelines*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/scripting/developer/cmdlet/strongly-encouraged-development-guidelines
- Microsoft. *Approved Verbs for PowerShell Commands*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/scripting/developer/cmdlet/approved-verbs-for-windows-powershell-commands
- Microsoft. *Everything you wanted to know about ShouldProcess*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/scripting/learn/deep-dives/everything-about-shouldprocess
- Microsoft. *about_Functions_Advanced_Parameters*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_functions_advanced_parameters
- Microsoft. *about_Comment_Based_Help*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_comment_based_help
- Microsoft. *How to write a PowerShell module manifest*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/scripting/developer/module/how-to-write-a-powershell-module-manifest
- Microsoft. *File.Replace Method*. Microsoft Learn. https://learn.microsoft.com/en-us/dotnet/api/system.io.file.replace
- Microsoft. *FileShare Enum*. Microsoft Learn. https://learn.microsoft.com/en-us/dotnet/api/system.io.fileshare
- Pester. *Quick Start*. https://pester.dev/docs/quick-start
- PoshCode. *The PowerShell Best Practices and Style Guide*. https://poshcode.gitbook.io/powershell-practice-and-style
- PowerShell. *PSScriptAnalyzer*. https://github.com/PowerShell/PSScriptAnalyzer

Gebruik van AI: de basis van dit onderdeel werd opgezet met hulp van Claude (Anthropic) en door de auteur nagekeken.
