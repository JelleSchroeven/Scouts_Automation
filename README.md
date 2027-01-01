# Scouts_Automation
 
A PowerShell automation for planning scout activities and camps. The tool processes which material each branch wants to take to camp, combines everything into one clear packing list for the truck and makes that list visible to everyone, so the leaders can easily check that everything is on board.
 
> Status: in development. This project is a school assignment for the course System Automation & Scripting (Erasmushogeschool Brussel, 3BaTI).
 
## Contents
 
1. [Problem](#problem)
2. [Solution](#solution)
3. [How it works](#how-it-works)
4. [Minimum Viable Product (MVP)](#minimum-viable-product-mvp)
5. [Extensions (after the MVP)](#extensions-after-the-mvp)
6. [Project structure](#project-structure)
7. [Functions](#functions)
8. [Requirements](#requirements)
9. [Installation](#installation)
10. [Usage](#usage)
11. [Tests](#tests)
12. [Progress](#progress)
13. [References](#references)
14. [Author](#author)
 
## Problem
 
In a scout group, preparing a camp takes a lot of manual work:
 
- There is no central request process and no shared list. Each branch (for example Wouters and Jonggivers) prepares its own material and only checks its own group.
- Material that is shared by several branches is brought twice or by nobody.
- Shortages are reported ad hoc in separate Discord messages, without a fixed format and without an overview.
- The stock is kept in scattered files that are not synchronised between the leaders' machines.
- The total weight of the load is not checked. Last year the truck was overloaded.
- The process returns every camp and every weekend, but is fully manual and error-prone.
 
## Solution
 
A PowerShell module that treats this process as infrastructure automation. PowerShell is the core of the project: file processing, validation, scheduled tasks, report generation, logging and deployment all happen in PowerShell. A possible web interface or Discord integration is only an extra control layer on top of the same engine.
 
Main parts:
 
- **Shared inbox:** each branch puts a request file (CSV) in a shared folder. The tool collects those files automatically, validates them and processes them in bulk. Processed files go to `archive/`, invalid ones to `rejected/` with a clear error message.
- **Highest-request rule:** because material is shared between branches, the tool uses the highest requested quantity for each item. Example: 6 shields for the Wouters and 4 for the Jonggivers give a combined need of 6 shields.
- **Stock check:** the stock is stored centrally (JSON) and protected with a lock mechanism and an automatic backup before every change.
- **Weight check:** every item has a weight. The tool calculates the total weight of the load and compares it with the maximum load capacity of the truck from the configuration. From 90 percent there is a warning, above 100 percent the status is TOO HEAVY.
- **Reports:** one combined material list with a checkbox column, a shortage list (shopping) and a weight report.
- **Scheduled task and deployment:** a scheduled task runs the processing periodically. An installation script sets everything up on a new machine.
- **Dry run, logging and tests:** `-WhatIf` shows what would happen without changing anything, all actions are logged with rotation, and the core logic is tested with Pester.
 
## How it works
 
```
Branch puts CSV in inbox/
        |
        v
Scheduled task starts Invoke-ScoutWorkflow
        |
        v
Read and validate  --(error)-->  rejected/ + error report
        |
        v
Combine requests (highest-request rule)
        |
        v
Check stock   -->  shortage list
        |
        v
Check weight  -->  OK / WARNING / TOO HEAVY
        |
        v
Reports in reports/, request to archive/, everything logged in logs/
```
 
## Minimum Viable Product (MVP)
 
The MVP is successful when the following twelve parts work:
 
| No | Part | Description | Status |
|---:|---|---|---|
| 1 | Data management | Read and manage activities, branches, material items (with weight per piece) and stock. See [docs/gegevensbeheer.md](docs/gegevensbeheer.md). | Basis done |
| 2 | Inbox processing | Automatically collect request files from a shared folder, validate, process and archive or reject them. | Done (starting automatically through the scheduled task follows in part 7) |
| 3 | Combining requests | Use the highest requested quantity for each item (highest-request rule). | Done: `Merge-ScoutRequest`, per activity |
| 4 | Checking stock | Compare the need with the stock and determine shortages. | Done: `Test-ScoutStock`, per activity |
| 5 | Weight check | Calculate the total weight and compare it with the maximum load capacity from the configuration, with a warning when it is exceeded. | Done: `Test-ScoutTruckLoad`, per activity |
| 6 | Generating reports | Combined material list with a checkbox column (per item the quantity and which branches need it), shortage list and weight report. | Partly: checklist and shopping list per activity with `Export-ScoutReport` (weight report follows) |
| 7 | Scheduled runs and deployment | Register a scheduled task through PowerShell and an installation script for several machines. | Planned |
| 8 | Backup and maintenance | Automatic backup of the stock before every change and rotation of old logs and backups. | Partly: backup of `stock.json` before every write, keeping the newest `Storage.BackupRetentionCount` backups (log rotation follows with the logging) |
| 9 | Dry-run mode | Simulate actions with `-WhatIf` (`SupportsShouldProcess`) without saving data or moving files. | Partly (all data management functions) |
| 10 | Proper logging | Time, log level (INFO, WARNING, ERROR), action, result and error details. Dry runs are clearly marked. Logs are rotated. | Planned |
| 11 | Error handling and validation | Catch invalid input, missing fields, unknown items and unexpected errors with understandable messages. | Partly (data management) |
| 12 | Tests and documentation | Test the core functionality with Pester and provide instructions for use. | Partly (data management) |
 
### Success criteria
 
- Request files from several branches are automatically collected from the inbox, validated and archived or rejected.
- Requests are combined using the highest-request rule.
- Stock, shortages and total weight are calculated correctly, with a warning when the load is too heavy.
- The processing runs automatically through a scheduled task and can be installed on a second machine with one script.
- A dry run shows what would happen without changing anything.
- Actions, errors and dry runs can be found in the logs.
- The most important scenarios are covered by Pester tests.
 
## Extensions (after the MVP)
 
These parts are only started once the full MVP works:
 
- Discord webhook for notifications (all branches have submitted, material is missing, truck too heavy), driven from PowerShell with `Invoke-RestMethod`.
- Web interface or Discord bot to submit requests.
- HTML overview as an extra report format.
- SQLite as an alternative data store (handles simultaneous writes better).
- CI/CD with GitHub Actions to run the Pester tests automatically.
- `FileSystemWatcher` as an alternative to the scheduled task, so new requests are processed immediately.
 
## Project structure
 
Folder structure (the folders with a * are created later by the tool itself and are in `.gitignore`):

```
Scouts_Automation/
  src/ScoutAutomation/
    ScoutAutomation.psd1   module manifest (version, compatibility, list of public functions)
    ScoutAutomation.psm1   loads Private/ and Public/ and the default configuration
    Public/                functions for the user, one function per file
    Private/               internal helper functions (storage, lock, conversions, errors)
  config/                  settings (paths, truck capacity, thresholds, lock timeout)
  data/                    branches, catalogue, stock and activities (JSON, not in git)
  examples/                example CSVs and a script to load them
  tests/                   Pester tests
  docs/                    analysis, design and explanation per part
  inbox/ *                 new requests from the branches
  archive/ *               processed requests (Paths.Archive)
  rejected/ *              quarantine: invalid requests with a reason file (Paths.Rejected)
  reports/ *               generated reports
  backups/ *               stock backups
  logs/ *                  log files
```

**Why Public and Private?** Only the functions in `Public/` are exported (listed explicitly in the manifest) and form the fixed "interface" for the user. The helper functions in `Private/` can only be reached inside the module. That way the internals (for example the storage, from JSON to SQLite) can change without breaking users' scripts. One function per file keeps the code clear and makes changes easy to follow in git.

**Why is `data/*.json` in `.gitignore`?** That is the real data of the scout group, which changes during use (just like logs and backups). Only `data/.gitkeep` is in git, so the folder exists. After a new clone, `Initialize-ScoutDataStore` creates the empty files. Example data is in `examples/`.

### Data formats
 
| Data | Format | Reason |
|---|---|---|
| Requests from the branches | CSV | Leaders can make them in Excel themselves, easy to read with `Import-Csv`. |
| Configuration | JSON | Nested settings, easy to validate with `ConvertFrom-Json`. |
| Catalogue and stock | JSON | Central storage with lock and backup. |
 
## Functions

### Available: Data management

| Function | Purpose |
|---|---|
| `Import-ScoutConfiguration`, `Get-ScoutConfiguration` | Load, validate and show the configuration |
| `Initialize-ScoutDataStore` | Create the data folder and empty data files (never overwrites) |
| `Get-`, `New-`, `Set-`, `Remove-ScoutBranch` | Manage branches |
| `Get-`, `New-`, `Set-`, `Remove-ScoutItem` | Manage material items with their weight per piece |
| `Get-ScoutStock`, `Set-ScoutStock` | Get, set (`-Quantity`) or adjust (`-Adjustment`) the stock |
| `Get-`, `New-`, `Set-`, `Remove-ScoutActivity` | Manage activities (camps, weekends), the branches that take part and the maximum load of the rented truck (`-MaxLoadKg`) |

### Available: Reading requests

| Function | Purpose |
|---|---|
| `Import-ScoutRequest` | Read request files (CSV) per branch and check them against the branches, catalogue and activities, without moving anything |
| `Receive-ScoutRequest` | Process the inbox: valid requests to `archive/`, invalid ones to quarantine (`rejected/`) with a reason file, with `-WhatIf` |

Besides the data folder, `Initialize-ScoutDataStore` also creates `inbox/`, `archive/` and `rejected/` if they are in the configuration. In production those paths point to the shared SMB folder, for example `\\server\scouts\inbox`.

### Available: Combining requests

| Function | Purpose |
|---|---|
| `Merge-ScoutRequest` | Combine the branches' requests using the highest-request rule: per activity and item the highest requested quantity, plus the branch(es) that asked for it (`HighestRequestBy`) and all branches that need the item (`RequestedBy`). Uses the newest quantity of each branch, and warns on a tie between different branches or when a branch lowers its quantity. |

### Available: Checking the stock

| Function | Purpose |
|---|---|
| `Test-ScoutStock` | Compare the combined need from `Merge-ScoutRequest` with the stock in `stock.json`: per activity and item what is needed, what is in stock and what is short (shortage = needed - stock, never below 0). Only reads, never changes the stock. |

### Available: Checking the weight

| Function | Purpose |
|---|---|
| `Test-ScoutTruckLoad` | Calculate the total weight per activity from the combined need and the weights in the catalogue, and compare it with the maximum load of the truck: the one of the activity, or else `Truck.MaxLoadKg` from the configuration. Only reads. |

### Available: Reports

| Function | Purpose |
|---|---|
| `Export-ScoutReport` | Write the checklist of each activity to `Paths.Reports` as a CSV file for Excel: per item a box to tick, the quantity and all branches that need it. Also writes a shopping list per activity as a PDF, with only the items that are short. Supports `-WhatIf`. |

Every function has help: `Get-Help New-ScoutItem -Full`. All design choices are in [docs/gegevensbeheer.md](docs/gegevensbeheer.md).

### Still to build
 
All functions follow the Verb-Noun convention with approved PowerShell verbs, `[CmdletBinding()]`, parameter validation and comment-based help.
 
| Function | Purpose |
|---|---|
| `Export-ScoutReport` (extend) | Add the weight report |
| `Remove-OldScoutFiles` | Clean up old logs (old stock backups are already removed automatically) |
| `Write-ScoutLog` | Central logging |
| `Register-ScoutScheduledTask` | Register the scheduled task |
| `Install-ScoutAutomation` | Install the module, configuration and scheduled task on a machine |
| `Invoke-ScoutWorkflow` | Run the full process, with support for `-WhatIf` |
 
## Requirements
 
- Windows PowerShell 5.1 or PowerShell 7 (the module is tested in both)
- Pester 5 or higher for the tests (Windows PowerShell comes with Pester 3.4, which is not enough)
- [PSWriteOffice](https://www.powershellgallery.com/packages/PSWriteOffice/4.1.0) 4.1.0 (MIT licence), exactly this version, for the shopping list as a PDF. Everything else works without it.
- Access to a shared folder (SMB share or synchronised cloud folder) for the inbox and the stock
 
## Installation
 
```powershell
# Preliminary example, may still change
git clone https://github.com/JelleSchroeven/Scouts_Automation.git
cd Scouts_Automation
# .\Install-ScoutAutomation.ps1 -SharePath '\\server\scouts'
```

For the shopping list, install PSWriteOffice from the PowerShell Gallery. Run this in every PowerShell version you use (`pwsh` and `powershell.exe` each have their own module folder):

```powershell
Install-Module PSWriteOffice -RequiredVersion 4.1.0 -Scope CurrentUser
```
 
## Usage
 
### Submitting a request (for the branches)
 
Each branch puts one CSV file with its material list in the folder `inbox/`. The file can simply be made in Excel: `;` and `,` as delimiters and "CSV UTF-8" or plain CSV are all recognised.

```csv
Tak;Artikel;Aantal;Activiteit
Wouters;Schild;6;Zomerkamp 2027
Wouters;Tent 6p;4;Zomerkamp 2027
```

- `Artikel` (item) and `Aantal` (quantity) are required. `Tak` (branch) and `Activiteit` (activity) are optional: without a column `Tak`, the tool takes the branch from the file name (`Wouters.csv`, `wouters_zomerkamp.csv`).
- One file per branch. Every item is listed only once and must exist in the catalogue.
- The quantity is a whole number from 1 to 100000.
- Examples are in `examples/aanvragen/` (three valid ones, one of them without a column `Tak`, and one with errors).

```powershell
# Read all requests from the inbox
Import-ScoutRequest

# Show the requested items per branch
Import-ScoutRequest | Select-Object -ExpandProperty Lines | Format-Table Branch, ItemName, Quantity

# Show rejected files and the reason, without moving anything
Import-ScoutRequest -ErrorVariable requestErrors -ErrorAction SilentlyContinue | Out-Null
$requestErrors | ForEach-Object { $_.Exception.Message }

# Process the inbox: first look, then for real
Receive-ScoutRequest -WhatIf
Receive-ScoutRequest | Format-Table FileName, Status, Branch, Reason
```

#### Combining requests (highest-request rule)

Material is shared between branches, so the requests are not added up: per activity and item the highest requested quantity applies. Wouters 6 and Jonggivers 4 shields for the same camp give 6 shields. Every activity starts from zero, so a weekend request never counts for the camp.

```powershell
# Combined need per activity and item, straight from the inbox
Import-ScoutRequest | Merge-ScoutRequest | Format-Table Activity, ItemName, Quantity, HighestRequestBy

# Process the inbox and combine only the valid requests (rejected files are skipped)
Receive-ScoutRequest | Merge-ScoutRequest

# Keep the warnings (a tie for the highest quantity, or a branch that lowered its quantity)
$need = Import-ScoutRequest | Merge-ScoutRequest -WarningVariable warnings
```

#### Checking the stock: what are we short of?

`Test-ScoutStock` takes the combined need and looks up the stock of every item. The shortage is the need minus the stock, never below 0. An item without a stock record (never counted) counts as 0, so everything needed of it is short.

| Item | Needed | InStock | Shortage |
|---|---:|---:|---:|
| Schild | 6 | 8 | 0 |
| Tent 6p | 8 | 6 | 2 |
| Slaapmat (never counted) | 10 | 0 | 10 |

Like the merge, the check works per activity, and every activity is compared with the full stock: material comes back after the camp, so the check never subtracts anything from the stock. Known limitation: two activities at the same time are each compared with the full stock, so together they may need more than the stock without a warning.

```powershell
# Need, stock and shortage per activity and item
Import-ScoutRequest | Merge-ScoutRequest | Test-ScoutStock

# Only what is short (the basis for the shopping list later on)
Import-ScoutRequest | Merge-ScoutRequest | Test-ScoutStock | Where-Object Shortage -gt 0
```

#### Checking the weight: does it fit on the truck?

`Test-ScoutTruckLoad` multiplies every quantity by the weight per piece from the catalogue and compares the total per activity with the maximum load of the truck.

| Load | Status | Message |
|---|---|---|
| Below 90% (`Truck.WarningThresholdPercent`) | `OK` | None |
| 90% up to and including 100% | `WARNING` | Warning |
| Above 100% | `TOO HEAVY` | Error `TruckOverloaded` with the number of kg overweight (the result is still returned, see `OverweightKg`) |

The full need is weighed, also what is not in stock: shortages are bought and then have to go on the truck as well. If an item is not in the catalogue, that activity gets the error `ItemNotFound` and no result, because the total would be too low.

```powershell
Import-ScoutRequest | Merge-ScoutRequest | Test-ScoutTruckLoad

# One-time check with another truck
Import-ScoutRequest | Merge-ScoutRequest | Test-ScoutTruckLoad -MaxLoadKg 12000
```

**Which truck?** That depends on what you can rent, so the maximum load is saved per activity:

```powershell
Set-ScoutActivity -Name 'Zomerkamp 2027' -MaxLoadKg 3500

# Back to the default from the configuration
Set-ScoutActivity -Name 'Zomerkamp 2027' -MaxLoadKg 0
```

An activity without its own maximum uses the default in `config/ScoutAutomation.config.json` (735 kg, a small truck). After changing that file, import the module again (`Import-Module ... -Force`):

```json
"Truck": {
    "MaxLoadKg": 735,
    "WarningThresholdPercent": 90
}
```

#### Writing the reports

`Export-ScoutReport` takes the combined need and writes two files per activity to `Paths.Reports` (default `reports/`): the checklist (CSV) and the shopping list (PDF). The folder is created if needed. The reports are in Dutch, because the leaders read them.

```powershell
# First look, then for real
Import-ScoutRequest | Merge-ScoutRequest | Export-ScoutReport -WhatIf
Import-ScoutRequest | Merge-ScoutRequest | Export-ScoutReport
```

The file `checklist_Zomerkamp 2027.csv` opens directly in Excel:

| Afgevinkt | Artikel | Aantal | Takken |
|---|---|---:|---|
| [ ] | Schild | 6 | Jonggivers, Wouters |
| [ ] | Seinvlag | 8 | Wouters |

- **Always pass all requests.** Every run overwrites the earlier report of the same activity. With only the newest requests, a correct report is replaced by an incomplete one.
- Copy or print a checklist before ticking items, for the same reason.
- If a report is open in Excel or in a PDF reader that locks the file, it cannot be overwritten. It gets the error `ReportWriteFailed`; the other reports are still written. Close the file and run again.
- Characters that are not allowed in a file name become a code (`Kamp A/B` becomes `Kamp A%2FB`). Requests without an activity get `checklist (zonder activiteit).csv` and `boodschappenlijst (zonder activiteit).pdf`.
- If a name looks cut off in Excel, widen the column: a CSV file cannot store column widths.

The file `boodschappenlijst_Zomerkamp 2027.pdf` (A4) lists only what is short according to `Test-ScoutStock`. The first column is empty, to tick on paper:

| Gekocht | Artikel | Nodig | In voorraad | Te kopen |
|---|---|---:|---:|---:|
| | Gasfles 10kg vol | 2 | 0 | 2 |
| | Tuinkaars | 5 | 4 | 1 |

- If nothing is short, the list says "Niets te kopen", so no old list stays behind.
- Full and empty gas bottles are two separate items in the catalogue. An empty bottle never counts as a full one.
- The stock is only read, never changed. Update it with `Set-ScoutStock` after shopping.
- **Two activities with the same shortage:** every activity is compared with the full stock, so the item is on both lists. Compare the lists before shopping, or you may buy it twice.
- If the stock cannot be read (`StockCheckFailed`) or PSWriteOffice 4.1.0 is missing (`PdfModuleMissing`), the checklists are still written, but no shopping list. An older shopping list then stays and may be outdated.
 
### Managing data (for the administrator)

Put the path in quotes, because it contains spaces:

```powershell
cd "C:\path\to\Scouts_Automation"
Import-Module .\src\ScoutAutomation\ScoutAutomation.psd1

# Create the storage and load example data (first look with -WhatIf)
.\examples\Initialize-ExampleData.ps1 -WhatIf
.\examples\Initialize-ExampleData.ps1

# Or load data from Excel yourself (Belgian Excel saves CSV with ';')
Import-Csv .\examples\takken.csv -Delimiter ';' | New-ScoutBranch
Import-Csv .\examples\catalogus.csv -Delimiter ';' | New-ScoutItem
Import-Csv .\examples\voorraad.csv -Delimiter ';' | Set-ScoutStock

# Daily use
New-ScoutActivity -Name 'Zomerkamp 2027' -StartDate 2027-07-21 -EndDate 2027-07-31 -Branch 'Wouters', 'Jonggivers'
Set-ScoutStock -ItemName 'Tent 6p' -Adjustment -1 -PassThru
Get-ScoutStock -IncludeMissing | Where-Object Quantity -eq 0
```

### Starting the process (for the administrator)
 
```powershell
# Simulation without changes
Invoke-ScoutWorkflow -WhatIf
 
# Real run
Invoke-ScoutWorkflow
```
 
## Tests
 
The tests use Pester 5 and work in a temporary folder (`TestDrive`), so the real data in `data/` is never touched.

```powershell
# Once: install Pester 5 (needed in Windows PowerShell 5.1)
Install-Module Pester -MinimumVersion 5.5 -Scope CurrentUser -Force -SkipPublisherCheck

# Run the tests (in pwsh or powershell)
Import-Module Pester -MinimumVersion 5.0
Invoke-Pester -Path .\tests -Output Detailed

# Static code analysis
Invoke-ScriptAnalyzer -Path .\src -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
```

| Test file | What it covers |
|---|---|
| `ScoutAutomation.Gegevensbeheer.Tests.ps1` | Configuration, data store, branches, items, stock, activities, locking, and the PowerShell guidelines for every public function |
| `ScoutAutomation.Aanvragen.Tests.ps1` | Reading and validating request CSVs (`Import-ScoutRequest`) |
| `ScoutAutomation.Inbox.Tests.ps1` | Processing the inbox into archive and quarantine (`Receive-ScoutRequest`) |
| `ScoutAutomation.Samenvoegen.Tests.ps1` | The highest-request rule (`Merge-ScoutRequest`): overlap, a single branch, an empty inbox, a tie with its warning, separate activities, and a branch that changes its quantity |
| `ScoutAutomation.StockCheck.Tests.ps1` | The stock check (`Test-ScoutStock`): shortage never below 0, an item without stock, separate activities, the stock stays unchanged, empty input, the real output of `Merge-ScoutRequest`, and a missing stock file |
| `ScoutAutomation.TruckLoad.Tests.ps1` | The weight check (`Test-ScoutTruckLoad`): the limits at 89, 90, 100 and 101%, the kg overweight, the truck per activity, another truck with `-MaxLoadKg`, no rounding errors, settings from the configuration, separate activities, an unknown item, empty input, the real output of `Merge-ScoutRequest`, and a missing catalogue file |
| `ScoutAutomation.Reports.Tests.ps1` | The reports (`Export-ScoutReport`): the content of the checklist and the shopping list, the real output of `Merge-ScoutRequest`, accents, file names, characters that are not allowed, overwriting, `-WhatIf`, a missing `Paths.Reports`, empty input, a report that is open in another program, a stock file that is missing or invalid, a missing PSWriteOffice, and two real PDFs (skipped without PSWriteOffice 4.1.0) |
| `ScoutAutomation.Backup.Tests.ps1` | The backup of `stock.json`: the copy holds the previous version, its name, keeping only the newest backups, no backup after a failed version check, nothing saved when the backup fails, only the stock is backed up, more writes in one second than the retention count, one person at a time on the stock (lock held from reading to saving, `DataFileLocked` when taken, a missing data folder gives `DataFileNotFound` at once), and the configuration setting |

The `Merge-ScoutRequest` tests build requests in memory, without CSV files or a data folder, so a failure there points at the highest-request rule and not at the import.

## Progress

An overview per version is in [CHANGELOG.md](CHANGELOG.md).

### 8 December 2026: data management basis (MVP 1)

- Set up the module `ScoutAutomation` with a manifest, `Public/` and `Private/`, following Microsoft's *Strongly Encouraged Development Guidelines*: approved verbs, singular names with the prefix `Scout`, `[CmdletBinding()]`, `SupportsShouldProcess` (`-WhatIf`, `-Confirm`), parameter validation, pipeline support, `-PassThru`, error messages with fixed error codes and comment-based help.
- Management of branches, material items (with weight), stock and activities, with consistency checks (no stock for an unknown item, no removal of a branch that is still linked to an activity).
- Storage in JSON with a lock file against simultaneous writes, a version check so another leader's changes are not silently overwritten, and atomic writes (first a temporary file, then replace in one step).
- Configuration in `config/ScoutAutomation.config.json`, relative paths are converted to full paths.
- Example CSVs and `examples/Initialize-ExampleData.ps1` to load data quickly.
- 89 Pester tests, tested in PowerShell 7 and Windows PowerShell 5.1. PSScriptAnalyzer reports no issues.
- Removed `data/*.json` from version control (`.gitignore`), added `data/.gitkeep`.
- Explanation of all choices in [docs/gegevensbeheer.md](docs/gegevensbeheer.md).

### 20 December 2026: reading requests per branch (start of MVP 2)

- New function `Import-ScoutRequest`: reads the branches' CSV requests from the inbox (`Paths.Inbox` in the configuration), a folder or a single file, also through the pipeline (`Get-ChildItem | Import-ScoutRequest`).
- Recognises the delimiter (`;` or `,`) and the encoding (UTF-8 with or without BOM, or Windows-1252) by itself, so a file straight from Excel works.
- Checks every file against the existing data: required columns, one existing branch per file, existing items without duplicates, whole quantities from 1 to 100000, and (optionally) an existing activity in which the branch takes part.
- All problems of a file are combined in one error message with line numbers (error code `RequestInvalid`). A bad file does not stop the others. The error contains the path, so the next step can move the file to `rejected/`.
- The function only reads and does not move anything yet. Archiving and rejecting follow in the next step (`Invoke-ScoutWorkflow`).
- Example requests in `examples/aanvragen/`.
- 37 new Pester tests, 126 in total, passing in PowerShell 7 and Windows PowerShell 5.1.

### 20 December 2026: processing the inbox, archive and quarantine (MVP 2 completed)

- New function `Receive-ScoutRequest`: takes all CSV files from the inbox, checks them and moves them. Valid requests go to `archive/` (processed), invalid ones to `rejected/` (quarantine) with a file `<name>.reason.txt` that says in plain language what has to be changed.
- Moved files get the date and time at the start of their name (`20261221-093000_wouters.csv`), so a new request from the same branch never overwrites an older one.
- Supports `-WhatIf` and `-Confirm` (`SupportsShouldProcess`): with `-WhatIf` nothing is moved or created.
- Robust: a file that is still open in Excel stays in the inbox for the next time, and if the shared folder is not reachable, the function stops with a clear error instead of processing only half of the files.
- One result is returned per file (`Status` Processed or Rejected, `Reason`, `Request`), so the next step (highest-request rule) only uses the valid requests.
- `Initialize-ScoutDataStore` now also creates the inbox, archive and quarantine folders.
- `Import-ScoutRequest` takes the branch from the file name if the column `Tak` is missing (`Wouters.csv`).
- 23 new Pester tests, 149 in total, passing in PowerShell 7 and Windows PowerShell 5.1. PSScriptAnalyzer reports no issues.

### 22 December 2026: combining requests with the highest-request rule (MVP 3)

- New function `Merge-ScoutRequest`: per activity and item it returns the highest requested quantity (`Quantity`) and the branch that asked for it (`HighestRequestBy`), instead of the sum. Results are sorted by activity and item.
- Per activity: every activity starts from zero, so the same item in two activities gives two separate results. Requests without an activity form a group of their own.
- On a tie between different branches, all of them are listed in `HighestRequestBy` (alphabetically) and a warning suggests bringing more. Two requests from the same branch never count as a tie.
- If a branch sends a newer request, its newest quantity per item counts, with a warning ("Are you sure?") when it is lower than before.
- Accepts the output of `Import-ScoutRequest` and of `Receive-ScoutRequest` directly through the pipeline. Rejected files are skipped, and an empty inbox returns no result and no error.
- 11 new Pester tests (overlap, single branch, empty inbox, tie, separate activities, changed quantities), 163 in total, passing in PowerShell 7 and Windows PowerShell 5.1. PSScriptAnalyzer reports no issues.

### 28 December 2026: checking the stock (MVP 4)

- New function `Test-ScoutStock`: takes the output of `Merge-ScoutRequest` and returns per activity and item `Needed`, `InStock` and `Shortage` (needed - stock, never below 0), with `HighestRequestBy` passed on.
- An item without a stock record counts as 0 in stock. Every item is returned, also without a shortage; `Where-Object Shortage -gt 0` keeps only the shortages.
- Per activity, each compared with the full stock. The function only reads: material comes back after the camp, so nothing is subtracted from the stock.
- A missing stock file stops the function with a clear error (`DataFileNotFound`).
- 10 new Pester tests (7 for the stock check and 3 guideline checks), 173 in total, passing in PowerShell 7 and Windows PowerShell 5.1. PSScriptAnalyzer reports no issues.

### 28 December 2026: backup of the stock (start of MVP 8)

- Only one person at a time can change the stock: `Set-ScoutStock` and `Remove-ScoutItem` keep `stock.json` locked from reading to saving. Someone else waits up to `Storage.LockTimeoutSeconds` and then gets `DataFileLocked`; nothing of theirs is changed.
- Every write to `stock.json` first copies the current file to `backups/`, for example `stock_20261228-104500.json`. This happens in `Save-ScoutData`, under the lock and just before the new version replaces the file. More writes in the same second get a counter (`stock_20261228-104500_1.json`, `_2`, ...), always one higher than the highest of that second.
- Why: the lock prevents two leaders from writing at the same time, but not that someone writes wrong data. With a backup you can always go back to the previous version.
- Only the newest backups are kept: `Storage.BackupRetentionCount` in the configuration (default 10). Files in `backups/` that someone put there by hand are never removed.
- If the backup fails, nothing is saved (error `BackupFailed`). Without `Paths.Backups` in the configuration no backup is made.
- 13 new Pester tests, 186 in total, passing in PowerShell 7 and Windows PowerShell 5.1. PSScriptAnalyzer reports no issues.

### 29 December 2026: checking the weight (MVP 5)

- New function `Test-ScoutTruckLoad`: total weight per activity from the catalogue, compared with the maximum load from the configuration. Warning from 90%, error with the kg overweight above 100%. `-MaxLoadKg` checks another truck once.
- The maximum load of the rented truck is saved per activity (`New-ScoutActivity` and `Set-ScoutActivity -MaxLoadKg`). Without it, the default from the configuration applies.
- An item that is not in the catalogue gives an error instead of silently counting as 0 kg.
- 25 new Pester tests (22 for the weight check and 3 guideline checks), 211 in total, passing in PowerShell 7 and Windows PowerShell 5.1. PSScriptAnalyzer reports no issues.

### 1 January 2027: the checklist (start of MVP 6)

- New function `Export-ScoutReport`: writes a checklist per activity to `reports/`, a CSV file for Excel with a box to tick, the quantity and all branches that need the item.
- `Merge-ScoutRequest` has a new property `RequestedBy` with every branch that asked for the item. `HighestRequestBy` keeps its meaning.
- Every run overwrites the earlier report, so there is always one current version. Always pass all requests.
- A report that is open in Excel gives a clear error, and the other reports are still written.
- 17 new Pester tests (13 for the reports, 1 for `RequestedBy` and 3 guideline checks), 228 in total, passing in PowerShell 7 and Windows PowerShell 5.1. PSScriptAnalyzer reports no issues.

### 1 January 2027: the shopping list

- `Export-ScoutReport` also writes a shopping list per activity, a PDF on A4 with the activity and the page number at the bottom of every page. The shortages come from `Test-ScoutStock`.
- The PDF is made with the external module PSWriteOffice 4.1.0. It is not in `RequiredModules`, so the rest of the module works without it.
- Without a readable stock there is no shopping list but an error, because "Niets te kopen" would then be a guess.
- The function that makes the PDF only gets a title, columns and rows, so later reports can use it too.
- 16 new Pester tests, 244 in total, passing in PowerShell 7 and Windows PowerShell 5.1. PSScriptAnalyzer reports no issues.
 
## References
 
External sources (consulted on: to be filled in before submission):
 
- Microsoft. *Register-ScheduledTask*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/scheduledtasks/register-scheduledtask
- Microsoft. *Everything you wanted to know about ShouldProcess*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/scripting/learn/deep-dives/everything-about-shouldprocess
- Microsoft. *Strongly Encouraged Development Guidelines*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/scripting/developer/cmdlet/strongly-encouraged-development-guidelines
- Microsoft. *about_Functions_Advanced_Parameters*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_functions_advanced_parameters
- Microsoft. *about_Comment_Based_Help*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_comment_based_help
- Microsoft. *Approved verbs for PowerShell commands*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/scripting/developer/cmdlet/approved-verbs-for-windows-powershell-commands
- Microsoft. *ConvertFrom-Json*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/convertfrom-json
- Microsoft. *Import-Csv*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/import-csv
- Microsoft. *ConvertFrom-Csv*. Microsoft Learn. https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/convertfrom-csv
- Pester. *Quick Start*. https://pester.dev/docs/quick-start
- PowerShell. *PSScriptAnalyzer*. https://github.com/PowerShell/PSScriptAnalyzer
- Evotec (Przemyslaw Klys). *PSWriteOffice* 4.1.0, MIT licence. https://www.powershellgallery.com/packages/PSWriteOffice/4.1.0 (source: https://github.com/EvotecIT/OfficeIMO)
- PoshCode. *The PowerShell Best Practices and Style Guide*. https://poshcode.gitbook.io/powershell-practice-and-style
- SQLite. *Appropriate Uses For SQLite*. https://www.sqlite.org/whentouse.html
- Discord. *Webhook resource*. Discord Developer Documentation. https://discord.com/developers/docs/resources/webhook
 
Use of AI: AI support (Claude, Anthropic) was used to write this documentation. The content is based on the author's own project proposal and was reviewed by the author. The documentation, help texts and messages were translated from Dutch to English with AI (Claude).
 
## Author
 
Jelle Schroeven, 3BaTI
Erasmushogeschool Brussel, Applied Computer Science
 
