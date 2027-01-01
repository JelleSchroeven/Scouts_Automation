#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
<#
    Pester tests for the data management part (MVP 1): configuration, storage, branches,
    material items, stock and activities.

    Run from the repository root:
        Invoke-Pester -Path .\tests -Output Detailed

    Every test works in its own empty data folder in TestDrive (a temporary folder that
    Pester cleans up after the test). The real data in data/ is never touched.
#>
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '',
    Justification = 'Pester: variables from BeforeEach and BeforeDiscovery are used in It blocks.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
    Justification = 'Test helper that only works in TestDrive.')]
param()

BeforeAll {
    $modulePath = "$PSScriptRoot/../src/ScoutAutomation/ScoutAutomation.psd1"
    Import-Module -Name $modulePath -Force

    # Creates a new configuration with an empty data folder and loads it.
    # Returns the path to the data folder.
    function New-TestDataStore {
        param(
            [switch] $SkipInitialize
        )
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().Guid)
        $null = New-Item -Path $root -ItemType Directory
        $configPath = Join-Path -Path $root -ChildPath 'config.json'

        @{
            Paths   = @{ Data = './data' }
            Truck   = @{ MaxLoadKg = 1000; WarningThresholdPercent = 90 }
            Storage = @{ LockTimeoutSeconds = 1 }
        } | ConvertTo-Json -Depth 3 | Set-Content -Path $configPath -Encoding UTF8

        Import-ScoutConfiguration -Path $configPath
        if (-not $SkipInitialize) {
            Initialize-ScoutDataStore
        }
        Join-Path -Path $root -ChildPath 'data'
    }
}

AfterAll {
    Remove-Module -Name ScoutAutomation -Force -ErrorAction SilentlyContinue
}

# Public functions report errors with $PSCmdlet.ThrowTerminatingError(). PowerShell then
# adds the function name to the ErrorId: 'ConfigurationNotFound,Import-ScoutConfiguration'.
# -ErrorId compares exactly, so the tests expect that full FullyQualifiedErrorId.
Describe 'Import-ScoutConfiguration' {

    It 'converts relative paths to full paths' {
        $dataPath = New-TestDataStore

        $config = Get-ScoutConfiguration
        [System.IO.Path]::IsPathRooted($config.Paths.Data) | Should -BeTrue
        $config.Paths.Data | Should -Be ([System.IO.Path]::GetFullPath($dataPath))
        $config.Storage.LockTimeoutSeconds | Should -Be 1
    }

    It 'rejects a file that does not exist' {
        { Import-ScoutConfiguration -Path (Join-Path $TestDrive 'bestaat-niet.json') } |
            Should -Throw -ErrorId 'ConfigurationNotFound,Import-ScoutConfiguration'
    }

    It 'rejects a configuration without a data folder' {
        $path = Join-Path $TestDrive 'zonder-data.json'
        '{ "Truck": { "MaxLoadKg": 1000 } }' | Set-Content -Path $path

        { Import-ScoutConfiguration -Path $path } | Should -Throw -ErrorId 'ConfigurationInvalid,Import-ScoutConfiguration'
    }

    It 'rejects an invalid load capacity' {
        $path = Join-Path $TestDrive 'capaciteit.json'
        '{ "Paths": { "Data": "./data" }, "Truck": { "MaxLoadKg": 0 } }' | Set-Content -Path $path

        { Import-ScoutConfiguration -Path $path } | Should -Throw -ExpectedMessage '*MaxLoadKg*'
    }

    It 'rejects a file with invalid JSON' {
        $path = Join-Path $TestDrive 'kapot.json'
        '{ this is not json' | Set-Content -Path $path

        { Import-ScoutConfiguration -Path $path } | Should -Throw -ErrorId 'ConfigurationInvalid,Import-ScoutConfiguration'
    }
}

Describe 'Initialize-ScoutDataStore' {

    It 'creates the data folder and four empty data files' {
        $dataPath = New-TestDataStore

        foreach ($file in 'branches.json', 'catalog.json', 'stock.json', 'activities.json') {
            $filePath = Join-Path $dataPath $file
            $filePath | Should -Exist
            (Get-Content -Path $filePath -Raw).Trim() | Should -Be '[]'
        }
    }

    It 'creates nothing with -WhatIf' {
        $dataPath = New-TestDataStore -SkipInitialize

        Initialize-ScoutDataStore -WhatIf

        $dataPath | Should -Not -Exist
    }

    It 'does not overwrite existing data' {
        $null = New-TestDataStore
        $null = New-ScoutBranch -Name 'Wouters'

        Initialize-ScoutDataStore

        Get-ScoutBranch | Should -HaveCount 1
    }

    It 'gives a clear error if the storage has not been created yet' {
        $null = New-TestDataStore -SkipInitialize

        { Get-ScoutItem } | Should -Throw -ErrorId 'DataFileNotFound,Get-ScoutItem'
    }
}

Describe 'Branches' {

    BeforeEach {
        $null = New-TestDataStore
    }

    It 'registers branches through the pipeline' {
        'Kapoenen', 'Wouters', 'Jonggivers' | New-ScoutBranch | Should -HaveCount 3

        Get-ScoutBranch | Should -HaveCount 3
        (Get-ScoutBranch -Name 'Wouters').PSObject.TypeNames | Should -Contain 'ScoutAutomation.Branch'
    }

    It 'rejects a duplicate branch, even with different casing' {
        $null = New-ScoutBranch -Name 'Wouters'

        $null = New-ScoutBranch -Name 'WOUTERS' -ErrorAction SilentlyContinue -ErrorVariable err

        $err | Should -HaveCount 1
        $err[0].FullyQualifiedErrorId | Should -BeLike 'BranchAlreadyExists*'
        Get-ScoutBranch | Should -HaveCount 1
    }

    It 'changes the description with Set-ScoutBranch' {
        $null = New-ScoutBranch -Name 'Wouters'

        Set-ScoutBranch -Name 'wouters' -Description '8 to 11 years'

        (Get-ScoutBranch -Name 'Wouters').Description | Should -Be '8 to 11 years'
    }

    It 'does not remove a branch that is still linked to an activity' {
        $null = New-ScoutBranch -Name 'Wouters'
        $null = New-ScoutActivity -Name 'Weekend' -StartDate '2027-03-05' -EndDate '2027-03-07' -Branch 'Wouters'

        Remove-ScoutBranch -Name 'Wouters' -ErrorAction SilentlyContinue -ErrorVariable err

        $err[0].FullyQualifiedErrorId | Should -BeLike 'BranchInUse*'
        Get-ScoutBranch | Should -HaveCount 1
    }

    It 'gives an error for an unknown name, but not for a search pattern without results' {
        Get-ScoutBranch -Name 'Bestaat niet' -ErrorAction SilentlyContinue -ErrorVariable err
        $err | Should -HaveCount 1

        Get-ScoutBranch -Name 'Z*' -ErrorVariable err2
        $err2 | Should -HaveCount 0
    }
}

Describe 'Material items' {

    BeforeEach {
        $dataPath = New-TestDataStore
        $catalogPath = Join-Path $dataPath 'catalog.json'
    }

    It 'reads a catalogue from a CSV with Dutch column names' {
        $csv = Join-Path $TestDrive 'catalogus.csv'
        @(
            'Artikel;Categorie;GewichtKg;Eenheid'
            'Tent 6p;Kampeermateriaal;18.5;stuk'
            'Schild;Spel;1.2;stuk'
            'Seinvlag;;0.3;'
        ) | Set-Content -Path $csv

        Import-Csv -Path $csv -Delimiter ';' | New-ScoutItem | Should -HaveCount 3

        $flag = Get-ScoutItem -Name 'Seinvlag'
        $flag.WeightKg | Should -BeOfType [double]
        $flag.WeightKg | Should -Be 0.3
        $flag.Category | Should -Be 'Algemeen'
        $flag.Unit | Should -Be 'stuk'
    }

    It 'saves one item as a JSON array (also in Windows PowerShell 5.1)' {
        $null = New-ScoutItem -Name 'Schild' -WeightKg 1.2

        (Get-Content -Path $catalogPath -Raw).TrimStart() | Should -BeLike '`[*'
    }

    It 'rejects a negative weight' {
        { New-ScoutItem -Name 'Schild' -WeightKg -1 } | Should -Throw
    }

    It 'saves the other items if one is a duplicate' {
        $null = New-ScoutItem -Name 'Schild' -WeightKg 1.2

        $items = @(
            [pscustomobject]@{ Name = 'Tent 6p'; WeightKg = 18.5 }
            [pscustomobject]@{ Name = 'schild'; WeightKg = 9 }
            [pscustomobject]@{ Name = 'Bijl'; WeightKg = 1.8 }
        )
        $null = $items | New-ScoutItem -ErrorAction SilentlyContinue -ErrorVariable err

        $err | Should -HaveCount 1
        Get-ScoutItem | Should -HaveCount 3
        (Get-ScoutItem -Name 'Schild').WeightKg | Should -Be 1.2
    }

    It 'changes only the given properties' {
        $null = New-ScoutItem -Name 'Tent 6p' -Category 'Kampeermateriaal' -WeightKg 18.5

        Set-ScoutItem -Name 'Tent 6p' -WeightKg 21

        $tent = Get-ScoutItem -Name 'Tent 6p'
        $tent.WeightKg | Should -Be 21
        $tent.Category | Should -Be 'Kampeermateriaal'
    }

    It 'changes nothing with -WhatIf' {
        $null = New-ScoutItem -Name 'Tent 6p' -WeightKg 18.5
        $before = (Get-FileHash -Path $catalogPath).Hash

        Set-ScoutItem -Name 'Tent 6p' -WeightKg 99 -WhatIf
        Remove-ScoutItem -Name 'Tent 6p' -WhatIf

        (Get-FileHash -Path $catalogPath).Hash | Should -Be $before
    }

    It 'filters with wildcards and by category' {
        $null = @(
            [pscustomobject]@{ Name = 'Tent 6p'; Category = 'Kampeermateriaal'; WeightKg = 18.5 }
            [pscustomobject]@{ Name = 'Tent 4p'; Category = 'Kampeermateriaal'; WeightKg = 12 }
            [pscustomobject]@{ Name = 'Kookpot'; Category = 'Keuken'; WeightKg = 4 }
        ) | New-ScoutItem

        Get-ScoutItem -Name 'tent*' | Should -HaveCount 2
        Get-ScoutItem -Category 'Keuken' | Should -HaveCount 1
    }

    It 'does not remove an item with stock without -Force' {
        $null = New-ScoutItem -Name 'Schild' -WeightKg 1.2
        Set-ScoutStock -ItemName 'Schild' -Quantity 6

        Remove-ScoutItem -Name 'Schild' -ErrorAction SilentlyContinue -ErrorVariable err

        $err[0].FullyQualifiedErrorId | Should -BeLike 'ItemHasStock*'
        Get-ScoutItem | Should -HaveCount 1
    }

    It 'removes an item together with its stock with -Force' {
        $null = New-ScoutItem -Name 'Schild' -WeightKg 1.2
        Set-ScoutStock -ItemName 'Schild' -Quantity 6

        Remove-ScoutItem -Name 'Schild' -Force

        Get-ScoutItem | Should -HaveCount 0
        Get-ScoutStock | Should -HaveCount 0
    }
}

Describe 'Stock' {

    BeforeEach {
        $dataPath = New-TestDataStore
        $stockPath = Join-Path $dataPath 'stock.json'
        $null = New-ScoutItem -Name 'Schild' -WeightKg 1.2
        $null = New-ScoutItem -Name 'Tent 6p' -WeightKg 18.5
    }

    It 'rejects stock for an unknown item' {
        Set-ScoutStock -ItemName 'Kano' -Quantity 2 -ErrorAction SilentlyContinue -ErrorVariable err

        $err[0].FullyQualifiedErrorId | Should -BeLike 'ItemNotFound*'
        Get-ScoutStock | Should -HaveCount 0
    }

    It 'sets the stock and then adjusts it' {
        Set-ScoutStock -ItemName 'Schild' -Quantity 6
        $result = Set-ScoutStock -ItemName 'Schild' -Adjustment -2 -PassThru

        $result.Quantity | Should -Be 4
        (Get-ScoutStock -ItemName 'Schild').Quantity | Should -Be 4
    }

    It 'uses the spelling from the catalogue' {
        Set-ScoutStock -ItemName 'schild' -Quantity 1

        (Get-ScoutStock).ItemName | Should -BeExactly 'Schild'
    }

    It 'never lets the stock become negative' {
        Set-ScoutStock -ItemName 'Schild' -Quantity 2
        $before = (Get-FileHash -Path $stockPath).Hash

        Set-ScoutStock -ItemName 'Schild' -Adjustment -3 -ErrorAction SilentlyContinue -ErrorVariable err

        $err[0].FullyQualifiedErrorId | Should -BeLike 'StockNegative*'
        (Get-FileHash -Path $stockPath).Hash | Should -Be $before
    }

    It 'shows items without a stock record with -IncludeMissing' {
        Set-ScoutStock -ItemName 'Schild' -Quantity 6

        Get-ScoutStock | Should -HaveCount 1
        $all = Get-ScoutStock -IncludeMissing
        $all | Should -HaveCount 2
        ($all | Where-Object ItemName -eq 'Tent 6p').Quantity | Should -Be 0
    }

    It 'processes a stocktake list through the pipeline in one write action' {
        @(
            [pscustomobject]@{ Artikel = 'Schild'; Aantal = 8 }
            [pscustomobject]@{ Artikel = 'Tent 6p'; Aantal = 3 }
        ) | Set-ScoutStock

        (Get-ScoutStock -ItemName 'Tent 6p').Quantity | Should -Be 3
        (Get-ScoutStock -ItemName 'Schild').LastUpdated | Should -BeOfType [datetime]
    }
}

Describe 'Activities' {

    BeforeEach {
        $null = New-TestDataStore
        $null = 'Wouters', 'Jonggivers', 'Givers' | New-ScoutBranch
    }

    It 'registers an activity and stores the dates correctly' {
        $null = New-ScoutActivity -Name 'Zomerkamp 2027' -StartDate '2027-07-21' -EndDate '2027-07-31' -Branch 'wouters', 'Jonggivers'

        $camp = Get-ScoutActivity -Name 'Zomerkamp 2027'
        $camp.StartDate | Should -Be ([datetime]'2027-07-21')
        $camp.EndDate | Should -BeOfType [datetime]
        $camp.Branches | Should -Be @('Wouters', 'Jonggivers')
    }

    It 'rejects an end date before the start date' {
        New-ScoutActivity -Name 'Fout' -StartDate '2027-07-31' -EndDate '2027-07-21' -Branch 'Wouters' -ErrorAction SilentlyContinue -ErrorVariable err

        $err[0].FullyQualifiedErrorId | Should -BeLike 'ActivityInvalidPeriod*'
        Get-ScoutActivity | Should -HaveCount 0
    }

    It 'rejects an unknown branch' {
        New-ScoutActivity -Name 'Weekend' -StartDate '2027-03-05' -EndDate '2027-03-07' -Branch 'Pioniers' -ErrorAction SilentlyContinue -ErrorVariable err

        $err[0].FullyQualifiedErrorId | Should -BeLike 'BranchNotFound*'
    }

    It 'replaces the branches with Set-ScoutActivity' {
        $null = New-ScoutActivity -Name 'Weekend' -StartDate '2027-03-05' -EndDate '2027-03-07' -Branch 'Wouters'

        Set-ScoutActivity -Name 'Weekend' -Branch 'Givers', 'Jonggivers'

        (Get-ScoutActivity -Name 'Weekend').Branches | Should -Be @('Givers', 'Jonggivers')
    }

    It 'filters by branch and by upcoming activities' {
        $null = New-ScoutActivity -Name 'Oud weekend' -StartDate '2020-03-05' -EndDate '2020-03-07' -Branch 'Wouters'
        $null = New-ScoutActivity -Name 'Zomerkamp 2099' -StartDate '2099-07-21' -EndDate '2099-07-31' -Branch 'Givers'

        Get-ScoutActivity -Branch 'Wouters' | Should -HaveCount 1
        (Get-ScoutActivity -Upcoming).Name | Should -Be 'Zomerkamp 2099'
    }
}

Describe 'Storage: lock, version check and broken files' {

    BeforeEach {
        $dataPath = New-TestDataStore
    }

    It 'does not write if someone else changed the file in the meantime' {
        InModuleScope ScoutAutomation {
            $snapshot = Read-ScoutData -Entity Branch

            # Someone else adds a branch in the meantime.
            $null = New-ScoutBranch -Name 'Wouters'

            $snapshot.Items.Add([pscustomobject]@{ Name = 'Givers'; Description = '' })
            { Save-ScoutData -Entity Branch -Items $snapshot.Items -ExpectedVersion $snapshot.Version } |
                Should -Throw -ErrorId 'DataFileChanged'
        }

        (Get-ScoutBranch).Name | Should -Be 'Wouters'
    }

    It 'waits for a lock and gives up after the timeout' {
        $lockPath = Join-Path $dataPath 'branches.json.lock'
        $lock = [System.IO.FileStream]::new($lockPath, 'OpenOrCreate', 'ReadWrite', 'None')
        try {
            { New-ScoutBranch -Name 'Wouters' } | Should -Throw -ErrorId 'DataFileLocked,New-ScoutBranch'
        }
        finally {
            $lock.Dispose()
        }

        # After the lock is released it works.
        New-ScoutBranch -Name 'Wouters' | Should -HaveCount 1
    }

    It 'gives a clear error for a broken data file' {
        'this is not json' | Set-Content -Path (Join-Path $dataPath 'catalog.json')

        { Get-ScoutItem } | Should -Throw -ErrorId 'DataFileInvalid,Get-ScoutItem'
    }

    It 'leaves no temporary or lock files behind' {
        $null = New-ScoutBranch -Name 'Wouters'

        Get-ChildItem -Path $dataPath -Filter '*.tmp' | Should -HaveCount 0
        Get-ChildItem -Path $dataPath -Filter '*.lock' | Should -HaveCount 0
    }
}

Describe 'Module follows the PowerShell guidelines' {

    BeforeDiscovery {
        $commands = Get-Command -Module ScoutAutomation -CommandType Function -ErrorAction SilentlyContinue
        if (-not $commands) {
            Import-Module -Name "$PSScriptRoot/../src/ScoutAutomation/ScoutAutomation.psd1" -Force
            $commands = Get-Command -Module ScoutAutomation -CommandType Function
        }
        $commandCases = foreach ($command in $commands) { @{ Command = $command } }
    }

    It '<Command> uses an approved verb' -ForEach $commandCases {
        (Get-Verb).Verb | Should -Contain $Command.Verb
    }

    It '<Command> has comment-based help with an example' -ForEach $commandCases {
        $help = Get-Help -Name $Command.Name -Full
        $help.Synopsis | Should -Not -BeNullOrEmpty
        $help.Examples | Should -Not -BeNullOrEmpty
    }

    It '<Command> supports -WhatIf if it changes something' -ForEach $commandCases {
        if ($Command.Verb -in 'New', 'Set', 'Remove', 'Initialize', 'Receive', 'Export') {
            $Command.Parameters.Keys | Should -Contain 'WhatIf'
        }
    }
}
