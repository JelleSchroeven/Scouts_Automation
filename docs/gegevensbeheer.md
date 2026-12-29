# Data management (MVP 1)

This document describes the data management part of the `ScoutAutomation` module: which data is managed, how it is stored, which functions there are and why they are built this way.

## 1. Scope

According to the project proposal (MVP 1): *read and manage activities, branches, material items (with weight per piece) and stock.*

| Data | File | Key | Fields |
|---|---|---|---|
| Branches | `data/branches.json` | `Name` | `Name`, `Description` |
| Material items (catalogue) | `data/catalog.json` | `Name` | `Name`, `Category`, `WeightKg`, `Unit` |
| Stock | `data/stock.json` | `ItemName` | `ItemName`, `Quantity`, `LastUpdated` |
| Activities | `data/activities.json` | `Name` | `Name`, `StartDate`, `EndDate`, `Location`, `Branches`, `MaxLoadKg` (maximum load of the rented truck, empty = the configuration) |

Not in this part (covered by other parts): reading request files from the inbox, the highest-request rule, the weight check, backups before every stock change and central logging (`Write-ScoutLog`). The storage layer is already built so that those parts can build on it.

## 2. Folder structure

```
src/ScoutAutomation/
  ScoutAutomation.psd1     module manifest (version, exports, compatibility)
  ScoutAutomation.psm1     loads Private/ and Public/, loads the default configuration
  Public/                  exported functions, one function per file
  Private/                 internal helper functions (storage, lock, conversions, errors)
config/ScoutAutomation.config.json
data/                      JSON files with the data (not in git, see .gitignore)
examples/                  example CSVs and a script to load them
tests/                     Pester tests
PSScriptAnalyzerSettings.psd1
```

## 3. Functions

| Function | Purpose |
|---|---|
| `Import-ScoutConfiguration` | Load and validate the configuration, convert relative paths to full paths |
| `Get-ScoutConfiguration` | Show the active configuration |
| `Initialize-ScoutDataStore` | Create the data folder and empty data files (never overwrites) |
| `Get-/New-/Set-/Remove-ScoutBranch` | Manage branches |
| `Get-/New-/Set-/Remove-ScoutItem` | Manage material items in the catalogue |
| `Get-ScoutStock`, `Set-ScoutStock` | Get, set (`-Quantity`) or adjust (`-Adjustment`) the stock |
| `Get-/New-/Set-/Remove-ScoutActivity` | Manage activities (camps, weekends) |

Every function has comment-based help: `Get-Help New-ScoutItem -Full`.

The files in `data/` are in `.gitignore`: they are the real data of the scout group (runtime data, just like `logs/` and `backups/`). Only `data/.gitkeep` is in git, so the folder exists. After a new clone, `Initialize-ScoutDataStore` creates the empty files. Example data is in `examples/`.

### Quick start

```powershell
Import-Module .\src\ScoutAutomation\ScoutAutomation.psd1

# Load example data (first see what would happen)
.\examples\Initialize-ExampleData.ps1 -WhatIf
.\examples\Initialize-ExampleData.ps1

# Load a catalogue from Excel (Belgian Excel saves CSV with ';')
Import-Csv .\examples\catalogus.csv -Delimiter ';' | New-ScoutItem

# Adjust the stock after a purchase and show the result
Set-ScoutStock -ItemName 'Tent 6p' -Adjustment 2 -PassThru

# Everything that is not in stock
Get-ScoutStock -IncludeMissing | Where-Object Quantity -eq 0
```

## 4. Guidelines applied

Based on Microsoft's *Strongly Encouraged Development Guidelines* and the PowerShell Practice and Style Guide.

| Guideline | How it is applied |
|---|---|
| Approved verbs | Only `Get`, `New`, `Set`, `Remove`, `Import`, `Initialize` (public) and `Read`, `Save`, `Lock`, `Resolve`, `ConvertTo` (internal). A Pester test checks this for every public function. |
| Singular nouns | `ScoutItem`, not `ScoutItems`. |
| Prefix on the noun | Everything starts with `Scout`, so there is no clash with other modules (for example, `Get-Item` already exists). |
| `[CmdletBinding()]` | On every function, so `-Verbose`, `-ErrorAction` and the other common parameters work. |
| `SupportsShouldProcess` | On every function that changes something (`New`, `Set`, `Remove`, `Initialize`). `-WhatIf` shows what would happen, `-Confirm` asks for confirmation. `ConfirmImpact` is `Low` for adding and `Medium` for changing or removing. |
| Parameter validation | `ValidateNotNullOrEmpty`, `ValidateLength`, `ValidateRange` (weight 0 to 10000 kg, stock never negative), `ValidateSet` for internal parameters. |
| Pipeline support | `ValueFromPipelineByPropertyName` with Dutch aliases (`Artikel`, `GewichtKg`, `Aantal`, ...), so `Import-Csv ... | New-ScoutItem` works directly. `begin`/`process`/`end`: read once, process per object, save once. |
| `-PassThru` | `Set-*` returns nothing by default, and the changed object with `-PassThru`. `New-*` always returns the new object. |
| Errors | Non-terminating with `$PSCmdlet.WriteError()` (one bad item does not stop the rest of the pipeline), terminating with `$PSCmdlet.ThrowTerminatingError()` (configuration or storage unusable). Every error has a fixed `ErrorId` (for example `ItemNotFound`, `StockNegative`) that scripts and tests can respond to. |
| Wildcards | `Get-*` supports `*` and `?` (`[SupportsWildcards()]`). An exact name that does not exist gives an error, a search pattern without results does not. |
| `OutputType` and `PSTypeName` | Every function declares what it returns. Objects have a type name such as `ScoutAutomation.Item`. |
| Comment-based help | `.SYNOPSIS`, `.DESCRIPTION`, `.PARAMETER`, `.EXAMPLE`, `.INPUTS`, `.OUTPUTS`, `.LINK`. |
| Explicit exports | `FunctionsToExport` in the manifest lists all functions, no wildcards. |

## 5. Design choices in the storage layer

All reads and writes go through two internal functions: `Read-ScoutData` and `Save-ScoutData`. Public functions never touch the files directly. Anyone who wants to use SQLite later (extension) only has to change these two functions.

**Lock (`Lock-ScoutDataFile`).** Before writing, `<file>.lock` is opened with `FileShare.None`. As long as it is open, no other process (not even on another machine through the shared folder) can write. If it is taken, the function retries until `Storage.LockTimeoutSeconds` from the configuration has passed. Because the operating system releases the lock if the process crashes, no orphaned lock is ever left behind.

**One person at a time on the stock.** For most data the lock is only held while writing, and the version check catches changes in between. For the stock that is not enough: `Set-ScoutStock` and `Remove-ScoutItem` take the lock on `stock.json` before they read it and only release it after saving (`Save-ScoutData -Lock`). So nobody else can start editing the stock in between; they wait and then get `DataFileLocked`. The lock is taken in the `end` block and released in `finally`. The `process` block only collects the input: Windows PowerShell 5.1 has no `clean` block, so a lock taken in `begin` or `process` would stay open if the pipeline broke off.

**Version check (optimistic concurrency).** `Read-ScoutData` remembers a SHA256 hash of the file. `Save-ScoutData` compares that hash again under the lock. If someone else changed the file in the meantime, nothing is written (`DataFileChanged`), instead of silently overwriting the other leader's changes.

**Backup (`Backup-ScoutDataFile`).** The lock prevents two leaders from writing at the same time, but not that someone writes wrong data. That is why `Save-ScoutData` copies the current `stock.json` to `Paths.Backups` (for example `stock_20261228-104500.json`) before every write to the stock. It does that under the lock, after the version check and just before the replace, so the backup is exactly the version that is about to be overwritten. More writes in the same second get a counter (`_1`, `_2`, ...), always the highest of that second plus one: a name that the cleanup freed is never reused, otherwise the newest backup would look like the oldest and be deleted. If the backup fails, nothing is saved (`BackupFailed`). Afterwards only the newest `Storage.BackupRetentionCount` backups (default 10) are kept. They are sorted by the timestamp in their name, because `File.Copy` keeps the date of the original file. Only files that match the naming pattern are removed, so a copy someone made by hand is never deleted. Without `Paths.Backups` in the configuration no backup is made.

**Atomic writes.** First write to `<file>.tmp`, then replace the original in one step with `[System.IO.File]::Replace()`. A crash while writing therefore never leaves half a JSON file behind.

**Why .NET instead of `Move-Item` or `Set-Content`?** Cmdlets in a function inherit `-WhatIf` and `-Confirm` from the caller. With `-Confirm` the user would then be asked twice. The public function decides through `ShouldProcess` whether anything is saved, the storage layer only carries it out.

**Windows PowerShell 5.1 and PowerShell 7.** The module has to work on both (`CompatiblePSEditions`), because 5.1 is installed by default on every Windows machine of the leaders. Points that the code takes care of:

- `ConvertFrom-Json` passes an array on as one object in 5.1, hence `foreach` instead of the pipeline.
- `ConvertTo-Json -InputObject @(...)`, so a single element is still saved as a JSON array.
- Dates are stored as ISO text (`yyyy-MM-dd`) and read with the invariant culture, so Belgian and American settings give the same result.
- Files are UTF-8 with BOM, otherwise 5.1 misreads letters such as é and ü.
- `[NullString]::Value` instead of `$null` in `File.Replace()`: PowerShell turns `$null` into an empty string for a .NET parameter of type `string`.

**Referential integrity.** Stock is only possible for an existing item. An item with stock is only removed with `-Force` (together with the stock). A branch that is linked to an activity cannot be removed. Names are compared case-insensitively and always stored in the spelling of the catalogue or branch list.

## 6. Tests and code analysis

```powershell
# Install Pester 5 (once)
Install-Module Pester -MinimumVersion 5.5 -Scope CurrentUser -Force -SkipPublisherCheck

# Run the tests
Invoke-Pester -Path .\tests -Output Detailed

# Static code analysis
Install-Module PSScriptAnalyzer -Scope CurrentUser
Invoke-ScriptAnalyzer -Path .\src -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
```

The tests work in `TestDrive` (a temporary Pester folder) and never touch the real `data/`. They cover: configuration (valid, missing, invalid), creating the storage and `-WhatIf`, all CRUD functions, CSV import through the pipeline, duplicate names, validation (negative weight, negative stock, end date before start date, unknown branch or item), referential integrity, the lock timeout, the version check, broken JSON files, and that every public function has an approved verb, help with an example and `-WhatIf` (if it changes something).

## 7. Recommendations for the next parts

- The planned names `Merge-MaterialRequests` and `Remove-OldScoutFiles` use a plural, which goes against the guideline for singular nouns. Proposal: `Merge-ScoutRequest` and `Remove-ScoutExpiredFile`. Use the prefix `Scout` for the other planned functions too (`Import-ScoutRequest`, `Test-ScoutRequest`, `Test-ScoutLoadWeight`, ...).
- Done: the stock backup is in `Save-ScoutData` itself (`Backup-ScoutDataFile`), not in a separate `Backup-ScoutStock`. That way every write to the stock gets a backup, also from `Remove-ScoutItem -Force`, and nobody can forget it.
- `Write-ScoutLog` can take over the `Write-Verbose` messages and the error codes (`ErrorId`).

## 8. Sources

Consulted on 8 December 2026.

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

Use of AI: the basis of this part was set up with the help of Claude (Anthropic) and reviewed by the author. This document was translated from Dutch to English with AI (Claude).
