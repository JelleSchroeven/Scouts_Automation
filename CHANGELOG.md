# Changelog

All notable changes to the `ScoutAutomation` module are listed in this file, newest first.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the version numbers follow [Semantic Versioning](https://semver.org/). The version number is also in the module manifest (`src/ScoutAutomation/ScoutAutomation.psd1`).

## [Unreleased]

Part 3 of the MVP: combining the branches' requests using the highest-request rule (block B2 of the planning).
Part 4 of the MVP: checking the combined need against the stock.
Part 5 of the MVP: checking the total weight against the maximum load of the truck.
Start of part 6 of the MVP: the checklist and the shopping list per activity.
Start of part 8 of the MVP: an automatic backup of the stock before every change.

### Added

- `Export-ScoutReport` also writes a shopping list per activity, as `boodschappenlijst_<activity>.pdf` (A4). It contains only the items that are short according to `Test-ScoutStock`, with the columns `Gekocht` (empty, to tick), `Artikel`, `Nodig`, `In voorraad` and `Te kopen`, or "Niets te kopen" if nothing is short. The `ScoutAutomation.Report` of this file has `Report` = `ShoppingList`.
- The shopping list needs the external module PSWriteOffice, exactly version 4.1.0 (MIT licence). It is not in `RequiredModules`. If it cannot be loaded, the error `PdfModuleMissing` gives the install command.
- If the stock cannot be read, the error `StockCheckFailed` follows. In both cases the checklists are still written, but no shopping list.
- New internal functions `ConvertTo-ScoutShoppingList` (the rows) and `New-ScoutReportPdf` (one table as a PDF, with a title, columns and rows as parameters).
- The message of `ReportWriteFailed` now mentions a PDF reader as well as Excel.
- 16 new Pester tests (244 tests in total). They pass in PowerShell 7 and Windows PowerShell 5.1.

- `Export-ScoutReport`: takes the output of `Merge-ScoutRequest` and writes a checklist per activity to `Paths.Reports`, as `checklist_<activity>.csv` (`;` as delimiter, UTF-8 with BOM for Excel). Columns: `Afgevinkt`, `Artikel`, `Aantal` and `Takken`. Returns one `ScoutAutomation.Report` per written file and supports `-WhatIf`.
- Every run overwrites the earlier report of the same activity, so always pass all requests.
- Characters that are not allowed in a file name are replaced by `%` and their hexadecimal code, so two activities never share a file. Requests without an activity get `checklist (zonder activiteit).csv`.
- A report that cannot be written, for example because it is open in Excel, gives the error `ReportWriteFailed` after all other reports are written. Without `Paths.Reports` the function stops with `FolderNotConfigured`.
- `Merge-ScoutRequest` returns a new property `RequestedBy`: every branch that asked for the item, whatever the quantity. `HighestRequestBy` is unchanged.
- New internal functions `ConvertTo-ScoutChecklist` and `Get-ScoutReportFileName`.
- 17 new Pester tests (228 tests in total). They pass in PowerShell 7 and Windows PowerShell 5.1.

- `Test-ScoutTruckLoad`: takes the output of `Merge-ScoutRequest`, calculates the total weight per activity with the weights from the catalogue, and compares it with the maximum load of the truck. Returns `TotalWeightKg`, `MaxLoadKg`, `OverweightKg`, `LoadPercent` and `Status` (`ScoutAutomation.TruckLoad`).
- From `Truck.WarningThresholdPercent` (default 90) up to and including 100% the status is `WARNING`, with a warning. Above 100% it is `TOO HEAVY`, with the non-terminating error `TruckOverloaded`, which says how many kg the load is overweight; the result is still returned.
- Activities have a new optional property `MaxLoadKg`, the maximum load of the truck rented for them, set with `New-ScoutActivity` or `Set-ScoutActivity -MaxLoadKg` (0 removes it). Without it, `Truck.MaxLoadKg` from the configuration applies. Existing `activities.json` files keep working.
- `Test-ScoutTruckLoad -MaxLoadKg` checks another truck once, without saving it.
- An activity with an item that is not in the catalogue gets the error `ItemNotFound` and no result, because its total would be too low.
- New internal function `ConvertTo-ScoutDecimal`, so a load of exactly 100% is not too heavy because of a rounding error.
- 25 new Pester tests for the weight check (211 tests in total), including the limits 89, 90, 100 and 101%. They pass in PowerShell 7 and Windows PowerShell 5.1.

- Only one person at a time can change the stock. `Set-ScoutStock` and `Remove-ScoutItem` keep `stock.json` locked from reading to saving, instead of only while writing. Someone else waits up to `Storage.LockTimeoutSeconds` and then gets `DataFileLocked`, without anything being changed. `Save-ScoutData` has a new parameter `-Lock` for a lock the caller already holds.
- Backup of `stock.json`: before every write to the stock, `Save-ScoutData` copies the current file to `Paths.Backups` as `stock_<yyyyMMdd-HHmmss>.json` (with a counter `_1`, `_2`, ... for more writes in the same second: always the highest counter of that second plus one, so a name freed by the cleanup is never reused). It does this under the lock, after the version check and just before the replace. If the backup fails, nothing is saved (`BackupFailed`). Without `Paths.Backups` no backup is made.
- New configuration setting `Storage.BackupRetentionCount` (1 to 1000, default 10): only that many of the newest backups are kept. Files in the backup folder that do not match the naming pattern are never removed.
- New internal function `Backup-ScoutDataFile`.
- 13 new Pester tests for the backup and the stock lock (186 tests in total), including more writes in one second than `BackupRetentionCount`, a stock lock that is held by someone else, and a missing data folder. They pass in PowerShell 7 and Windows PowerShell 5.1.

- `Test-ScoutStock`: takes the output of `Merge-ScoutRequest` and looks up the stock of every item in `stock.json`. Per activity and item it returns `Needed`, `InStock` and `Shortage` (needed minus stock, never below 0), with `HighestRequestBy` passed on (`ScoutAutomation.StockCheck`).
- An item without a stock record counts as 0 in stock, so everything needed of it is short. Every item is returned, also without a shortage; filter on `Shortage -gt 0` for the shortages only.
- The stock check works per activity, and every activity is compared with the full stock. It only reads: material comes back after the camp, so nothing is subtracted from the stock. A missing stock file stops it with the error `DataFileNotFound`.
- 10 new Pester tests for the stock check (173 tests in total), including the 3 guideline checks for the new function. They pass in PowerShell 7 and Windows PowerShell 5.1.

- `Merge-ScoutRequest`: combines requests using the highest-request rule. Material is shared between branches, so for each item the highest requested quantity applies instead of the sum (Wouters 6 and Jonggivers 4 shields give 6 shields).
- The highest-request rule applies per activity: every activity starts from zero, and requests without an activity form a group of their own.
- Each result (`ScoutAutomation.MergedRequestLine`) has `Activity`, `ItemName`, `Quantity` and `HighestRequestBy`, the branch that asked for the highest quantity. Results are sorted by activity and item.
- On a tie between different branches, all of them are listed in `HighestRequestBy` (alphabetically) and a warning suggests bringing more. Two requests from the same branch never count as a tie.
- If a branch sends several requests for the same activity, its newest quantity per item counts. If it is lower than before, a warning asks whether the branch is sure. An item missing from the newer request keeps its earlier quantity.
- Requests (`ScoutAutomation.Request`) have a new property `SubmittedAt`: when the file was last saved. It decides which request is the newest.
- Accepts the output of `Import-ScoutRequest` and of `Receive-ScoutRequest` directly through the pipeline. Rejected files are skipped, and an empty inbox returns no result and no error.
- 11 new Pester tests (163 tests in total): overlap, a single branch, an empty inbox, a tie, separate activities, lowered, raised and missing quantities, and `SubmittedAt`. They pass in PowerShell 7 and Windows PowerShell 5.1.

### Changed

- `Truck.MaxLoadKg` in the default configuration is now 735 kg instead of 3500 kg.
- All help, messages, comments, test descriptions and documentation are now in English. CSV column names (`Tak`, `Artikel`, `Aantal`, `Activiteit`) stay Dutch, because the leaders fill them in; English names still work too.
- The reason file next to a rejected request is now called `<name>.reason.txt` instead of `<naam>.reden.txt`.
- README: MVP part 3 marked as done, `Merge-ScoutRequest` added to the available functions (replacing the planned name `Merge-MaterialRequests`), with usage examples, an overview of the test files, and a progress entry.
- README: MVP part 4 marked as done, `Test-ScoutStock` added to the available functions (replacing the planned name `Test-MaterialAvailability`), with an example table, usage examples, the new test file and a progress entry.
- README: MVP part 5 marked as done, `Test-ScoutTruckLoad` added to the available functions (replacing the planned name `Test-LoadWeight`).
- README and `docs/gegevensbeheer.md`: the stock backup is explained, MVP part 8 is marked as partly done, and the planned `Backup-ScoutStock` is no longer needed.

## [0.2.0] - 2026-12-20

Part 2 of the MVP: collecting the branches' material requests through the inbox (block B1 of the planning).

### Added

- `Import-ScoutRequest`: reads the branches' CSV requests from the inbox (`Paths.Inbox`), a folder or a single file, also through the pipeline. Only reads, moves nothing.
- Recognises the delimiter (`;` or `,`) and the encoding (UTF-8 with or without BOM, Windows-1252), so a CSV straight from Excel works.
- Checks every request against the existing data: required columns, one existing branch per file, items from the catalogue without duplicates, whole quantities from 1 to 100000 and an optional activity in which the branch takes part. All problems of a file are combined in one message with line numbers.
- The branch is taken from the file name (`Wouters.csv`, `wouters_zomerkamp.csv`) if the column `Tak` is missing.
- `Receive-ScoutRequest`: processes the inbox. Valid requests go to the folder with processed requests (`Paths.Archive`), invalid ones to quarantine (`Paths.Rejected`) with a file `<naam>.reden.txt`. Supports `-WhatIf` and `-Confirm`.
- Moved files get the date and time at the start of their name, so a new request never overwrites an older one.
- Example requests in `examples/aanvragen/` (three valid ones and one with errors).
- 60 Pester tests for reading and processing requests (149 in total), passing in PowerShell 7 and Windows PowerShell 5.1.

### Changed

- `Initialize-ScoutDataStore` now also creates the folders for the inbox, processed requests and quarantine if they are in the configuration.
- The guidelines test now also checks that `Receive-*` functions support `-WhatIf`.

### Safety and robustness

- A request that is still open (for example in Excel) stays in the inbox and is tried again at the next run.
- If the inbox, archive or quarantine folder is not reachable, `Receive-ScoutRequest` stops with a clear error instead of processing only half of the files.

## [0.1.0] - 2026-12-08

Part 1 of the MVP: data management.

### Added

- Module `ScoutAutomation` with a manifest, `Public/` and `Private/`, one function per file.
- Configuration in JSON (`Import-ScoutConfiguration`, `Get-ScoutConfiguration`), relative paths become full paths.
- `Initialize-ScoutDataStore` to create the data folder and empty data files.
- Management of branches, material items (with weight), stock and activities (`Get-`, `New-`, `Set-`, `Remove-`).
- Storage in JSON with a lock file, a version check and atomic writes.
- Example CSVs and `examples/Initialize-ExampleData.ps1`.
- 89 Pester tests, passing in PowerShell 7 and Windows PowerShell 5.1.
