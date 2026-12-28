#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
<#
    Pester tests for the backup of stock.json (Backup-ScoutDataFile, called by Save-ScoutData).

    Run from the repository root:
        Invoke-Pester -Path .\tests\ScoutAutomation.Backup.Tests.ps1 -Output Detailed

    Every test works in its own folder in TestDrive. The real data/ and backups/ are never touched.
#>
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '',
    Justification = 'Pester: variables from BeforeEach are used in It blocks.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
    Justification = 'Test helper that only works in TestDrive.')]
param()

BeforeAll {
    $modulePath = "$PSScriptRoot/../src/ScoutAutomation/ScoutAutomation.psd1"
    Import-Module -Name $modulePath -Force

    # Creates a configuration with a data folder, optionally a backup folder, and the items
    # Schild and Tent 6p. Returns the paths that the tests need.
    function New-TestBackupStore {
        param(
            [int] $RetentionCount = 3,
            [switch] $WithoutBackupPath
        )
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().Guid)
        $null = New-Item -Path $root -ItemType Directory
        $configPath = Join-Path -Path $root -ChildPath 'config.json'

        $paths = @{ Data = './data' }
        if (-not $WithoutBackupPath) {
            $paths.Backups = './backups'
        }
        @{
            Paths   = $paths
            Truck   = @{ MaxLoadKg = 1000; WarningThresholdPercent = 90 }
            Storage = @{ LockTimeoutSeconds = 1; BackupRetentionCount = $RetentionCount }
        } | ConvertTo-Json -Depth 3 | Set-Content -Path $configPath -Encoding UTF8

        Import-ScoutConfiguration -Path $configPath
        Initialize-ScoutDataStore
        $null = New-ScoutItem -Name 'Schild' -WeightKg 1.2
        $null = New-ScoutItem -Name 'Tent 6p' -WeightKg 18.5

        [pscustomobject]@{
            Root       = $root
            ConfigPath = $configPath
            StockPath  = Join-Path $root 'data/stock.json'
            BackupPath = Join-Path $root 'backups'
        }
    }

    # The backups of stock.json, without files that someone put there by hand.
    function Get-TestBackup {
        param([string] $BackupPath)
        if (-not (Test-Path -LiteralPath $BackupPath)) {
            return
        }
        Get-ChildItem -LiteralPath $BackupPath -File |
            Where-Object Name -Match '^stock_\d{8}-\d{6}(_\d+)?\.json$'
    }
}

AfterAll {
    Remove-Module -Name ScoutAutomation -Force -ErrorAction SilentlyContinue
}

Describe 'Backup of stock.json when saving' {

    BeforeEach {
        $store = New-TestBackupStore
    }

    It 'copies the previous version to the backup folder before writing' {
        Set-ScoutStock -ItemName 'Schild' -Quantity 6
        $previous = Get-Content -LiteralPath $store.StockPath -Raw

        Set-ScoutStock -ItemName 'Schild' -Quantity 2

        $contents = Get-TestBackup -BackupPath $store.BackupPath |
            ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw }
        $contents | Should -Contain $previous
        (Get-ScoutStock -ItemName 'Schild').Quantity | Should -Be 2
    }

    It 'names the backup after the date and time, like stock_20261228-104500.json' {
        Set-ScoutStock -ItemName 'Schild' -Quantity 6

        $backup = @(Get-TestBackup -BackupPath $store.BackupPath)
        $backup | Should -HaveCount 1
        $backup[0].Name | Should -Match '^stock_\d{8}-\d{6}\.json$'
    }

    It 'keeps only the newest BackupRetentionCount backups and leaves other files alone' {
        $null = New-Item -Path $store.BackupPath -ItemType Directory
        foreach ($stamp in '20200101-000000', '20200102-000000', '20200103-000000', '20200104-000000') {
            '[]' | Set-Content -LiteralPath (Join-Path $store.BackupPath "stock_$stamp.json")
        }
        'manual copy' | Set-Content -LiteralPath (Join-Path $store.BackupPath 'stock_before-camp.json')

        # Two writes within the same second: the second backup gets a counter (_1).
        Set-ScoutStock -ItemName 'Schild' -Quantity 6
        Set-ScoutStock -ItemName 'Schild' -Quantity 7

        $names = @(Get-TestBackup -BackupPath $store.BackupPath).Name
        $names | Should -HaveCount 3
        $names | Should -Contain 'stock_20200104-000000.json'
        $names | Should -Not -Contain 'stock_20200103-000000.json'
        Join-Path $store.BackupPath 'stock_before-camp.json' | Should -Exist
    }

    It 'keeps the newest backups with more writes in one second than BackupRetentionCount' {
        # Freeze the clock: all 15 writes fall in the same second, so the backups only differ
        # in their counter. Retention is 3.
        Mock -CommandName Get-Date -ModuleName ScoutAutomation -MockWith { [datetime]'2026-12-28T10:45:00' }

        foreach ($quantity in 1..15) {
            Set-ScoutStock -ItemName 'Schild' -Quantity $quantity
        }

        # Every backup holds the version before a write: the last three hold 12, 13 and 14.
        $kept = @(Get-TestBackup -BackupPath $store.BackupPath)
        $kept | Should -HaveCount 3
        $quantities = foreach ($backup in $kept) {
            foreach ($record in (Get-Content -LiteralPath $backup.FullName -Raw | ConvertFrom-Json)) {
                [int]$record.Quantity
            }
        }
        ($quantities | Sort-Object) | Should -Be @(12, 13, 14)
        (Get-ScoutStock -ItemName 'Schild').Quantity | Should -Be 15
    }

    It 'makes no backup when the version check fails' {
        InModuleScope ScoutAutomation {
            $snapshot = Read-ScoutData -Entity Stock
            Set-ScoutStock -ItemName 'Schild' -Quantity 6
            $script:backupsBefore = @([System.IO.Directory]::GetFiles($script:ScoutConfig.Paths.Backups)).Count

            { Save-ScoutData -Entity Stock -Items $snapshot.Items -ExpectedVersion $snapshot.Version } |
                Should -Throw -ErrorId 'DataFileChanged'

            @([System.IO.Directory]::GetFiles($script:ScoutConfig.Paths.Backups)).Count | Should -Be $script:backupsBefore
        }
    }

    It 'saves nothing when the backup fails' {
        Set-ScoutStock -ItemName 'Schild' -Quantity 6
        $before = (Get-FileHash -LiteralPath $store.StockPath).Hash
        # A file with the name of the backup folder: the folder cannot be used.
        Remove-Item -LiteralPath $store.BackupPath -Recurse -Force
        'not a folder' | Set-Content -LiteralPath $store.BackupPath

        { Set-ScoutStock -ItemName 'Schild' -Quantity 2 } | Should -Throw -ErrorId 'BackupFailed,Set-ScoutStock'

        (Get-FileHash -LiteralPath $store.StockPath).Hash | Should -Be $before
        Get-ChildItem -Path (Split-Path $store.StockPath) -Filter '*.tmp' | Should -HaveCount 0
        Get-ChildItem -Path (Split-Path $store.StockPath) -Filter '*.lock' | Should -HaveCount 0
    }

    It 'only backs up the stock, not the other data files' {
        $null = New-ScoutBranch -Name 'Wouters'

        Get-TestBackup -BackupPath $store.BackupPath | Should -HaveCount 0
        if (Test-Path -LiteralPath $store.BackupPath) {
            Get-ChildItem -LiteralPath $store.BackupPath | Should -HaveCount 0
        }
    }
}

Describe 'Stock: one person at a time' {

    BeforeEach {
        $store = New-TestBackupStore
        Set-ScoutStock -ItemName 'Schild' -Quantity 6
    }

    It 'stops with DataFileLocked while someone else holds the stock lock, and changes nothing' {
        $before = (Get-FileHash -LiteralPath $store.StockPath).Hash
        $backupsBefore = @(Get-TestBackup -BackupPath $store.BackupPath).Count

        $lock = [System.IO.FileStream]::new("$($store.StockPath).lock", 'OpenOrCreate', 'ReadWrite', 'None')
        try {
            { Set-ScoutStock -ItemName 'Schild' -Quantity 2 } | Should -Throw -ErrorId 'DataFileLocked,Set-ScoutStock'
            { Remove-ScoutItem -Name 'Schild' -Force } | Should -Throw -ErrorId 'DataFileLocked,Remove-ScoutItem'
        }
        finally {
            $lock.Dispose()
        }

        (Get-FileHash -LiteralPath $store.StockPath).Hash | Should -Be $before
        @(Get-TestBackup -BackupPath $store.BackupPath).Count | Should -Be $backupsBefore
        Get-ScoutItem -Name 'Schild' | Should -HaveCount 1

        # After the lock is released it works again.
        Set-ScoutStock -ItemName 'Schild' -Quantity 2
        (Get-ScoutStock -ItemName 'Schild').Quantity | Should -Be 2
    }

    It 'reports a missing data folder at once instead of waiting for a busy lock' {
        Remove-Item -LiteralPath (Split-Path $store.StockPath) -Recurse -Force

        $timer = [System.Diagnostics.Stopwatch]::StartNew()
        { Remove-ScoutItem -Name 'Schild' -Force } | Should -Throw -ErrorId 'DataFileNotFound,Remove-ScoutItem'
        $timer.Stop()

        # The lock timeout in the test configuration is 1 second: no waiting means well below it.
        $timer.ElapsedMilliseconds | Should -BeLessThan 900
    }

    It 'already holds the stock lock while it reads the stock' {
        # While Set-ScoutStock reads the stock, check whether the lock is taken: then nobody
        # else can start editing between reading and saving.
        InModuleScope ScoutAutomation {
            # Same as Read-ScoutData, plus a check on the stock lock at the moment of reading.
            Mock -CommandName Read-ScoutData -MockWith {
                $path = Get-ScoutDataFilePath -Entity $Entity
                if ($Entity -eq 'Stock') {
                    $script:stockLockHeldWhileReading = $false
                    try {
                        $probe = [System.IO.FileStream]::new("$path.lock", 'Open', 'ReadWrite', 'None')
                        $probe.Dispose()
                    }
                    catch [System.IO.FileNotFoundException] {
                        $script:stockLockHeldWhileReading = $false
                    }
                    catch [System.IO.IOException] {
                        $script:stockLockHeldWhileReading = $true
                    }
                }
                $items = [System.Collections.Generic.List[object]]::new()
                foreach ($record in ([System.IO.File]::ReadAllText($path) | ConvertFrom-Json)) {
                    $items.Add((ConvertTo-ScoutObject -Entity $Entity -InputObject $record))
                }
                [pscustomobject]@{ Entity = $Entity; Path = $path; Version = (Get-ScoutFileVersion -Path $path); Items = $items }
            }

            Set-ScoutStock -ItemName 'Schild' -Adjustment 1

            $script:stockLockHeldWhileReading | Should -BeTrue
        }
        (Get-ScoutStock -ItemName 'Schild').Quantity | Should -Be 7
        Get-ChildItem -Path (Split-Path $store.StockPath) -Filter '*.lock' | Should -HaveCount 0
    }
}

Describe 'Backup configuration' {

    It 'still saves without Paths.Backups, but makes no backup' {
        $store = New-TestBackupStore -WithoutBackupPath

        Set-ScoutStock -ItemName 'Schild' -Quantity 6

        (Get-ScoutStock -ItemName 'Schild').Quantity | Should -Be 6
        $store.BackupPath | Should -Not -Exist
    }

    It 'uses 10 backups by default' {
        $path = Join-Path $TestDrive 'default-retention.json'
        '{ "Paths": { "Data": "./data" }, "Truck": { "MaxLoadKg": 1000 } }' | Set-Content -Path $path

        (Import-ScoutConfiguration -Path $path -PassThru).Storage.BackupRetentionCount | Should -Be 10
    }

    It 'rejects a BackupRetentionCount below 1' {
        $path = Join-Path $TestDrive 'bad-retention.json'
        '{ "Paths": { "Data": "./data" }, "Truck": { "MaxLoadKg": 1000 }, "Storage": { "BackupRetentionCount": 0 } }' |
            Set-Content -Path $path

        { Import-ScoutConfiguration -Path $path } | Should -Throw -ErrorId 'ConfigurationInvalid,Import-ScoutConfiguration'
    }
}
