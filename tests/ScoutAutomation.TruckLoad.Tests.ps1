#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
<#
    Pester tests for checking the total weight against the truck (Test-ScoutTruckLoad).

    Run from the repository root:
        Invoke-Pester -Path .\tests\ScoutAutomation.TruckLoad.Tests.ps1 -Output Detailed

    Every test works in its own data folder in TestDrive. The truck can carry 7000 kg and
    a 'Patrouilletent' weighs 70 kg, so 90 tents are exactly 90%. The real data/ is never touched.
#>
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
    Justification = 'Test helpers that only work in TestDrive or in memory.')]
param()

BeforeAll {
    $modulePath = "$PSScriptRoot/../src/ScoutAutomation/ScoutAutomation.psd1"
    Import-Module -Name $modulePath -Force

    # Creates a configuration with its own data folder and fills the catalogue.
    function Initialize-TestTruck {
        param(
            [double] $MaxLoadKg = 7000,
            [double] $WarningThresholdPercent = 90
        )
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().Guid)
        $null = New-Item -Path $root -ItemType Directory
        $configPath = Join-Path -Path $root -ChildPath 'config.json'

        @{
            Paths   = @{ Data = './data' }
            Truck   = @{ MaxLoadKg = $MaxLoadKg; WarningThresholdPercent = $WarningThresholdPercent }
            Storage = @{ LockTimeoutSeconds = 1 }
        } | ConvertTo-Json -Depth 3 | Set-Content -Path $configPath -Encoding UTF8

        Import-ScoutConfiguration -Path $configPath
        Initialize-ScoutDataStore
        $null = New-ScoutItem -Name 'Patrouilletent' -WeightKg 70
        $null = New-ScoutItem -Name 'Tent 6p' -WeightKg 18.5
        $null = New-ScoutItem -Name 'Touw' -WeightKg 0.1
        $null = New-ScoutItem -Name 'Haring' -WeightKg 0.01
    }

    # Builds one line of combined need, as Merge-ScoutRequest returns it.
    function New-TestNeed {
        param(
            [string] $ItemName,
            [int] $Quantity,
            [string] $Activity = 'Zomerkamp 2027'
        )
        [pscustomobject]@{
            PSTypeName       = 'ScoutAutomation.MergedRequestLine'
            Activity         = $Activity
            ItemName         = $ItemName
            Quantity         = $Quantity
            HighestRequestBy = @('Wouters')
        }
    }

    # Runs the check and collects the results, warnings and errors.
    function Invoke-TestLoad {
        param([object[]] $Need)
        $result = @($Need | Test-ScoutTruckLoad -WarningVariable warnings -WarningAction SilentlyContinue `
                -ErrorVariable problems -ErrorAction SilentlyContinue)
        [pscustomobject]@{
            Result   = $result
            Warnings = @($warnings)
            Errors   = @($problems)
        }
    }
}

AfterAll {
    Remove-Module -Name ScoutAutomation -Force -ErrorAction SilentlyContinue
}

Describe 'Test-ScoutTruckLoad: limits' {

    BeforeEach {
        Initialize-TestTruck
    }

    It 'gives <Status> at <Percent>% (<WarningCount> warning(s), <ErrorCount> error(s))' -TestCases @(
        @{ Percent = 89; Status = 'OK'; WarningCount = 0; ErrorCount = 0 }
        @{ Percent = 90; Status = 'WARNING'; WarningCount = 1; ErrorCount = 0 }
        @{ Percent = 100; Status = 'WARNING'; WarningCount = 1; ErrorCount = 0 }
        @{ Percent = 101; Status = 'TOO HEAVY'; WarningCount = 0; ErrorCount = 1 }
    ) {
        param($Percent, $Status, $WarningCount, $ErrorCount)

        $check = Invoke-TestLoad -Need (New-TestNeed -ItemName 'Patrouilletent' -Quantity $Percent)

        $check.Result | Should -HaveCount 1
        $check.Result[0].LoadPercent | Should -Be $Percent
        $check.Result[0].Status | Should -Be $Status
        $check.Warnings | Should -HaveCount $WarningCount
        $check.Errors | Should -HaveCount $ErrorCount
        if ($ErrorCount -gt 0) {
            $check.Errors[0].FullyQualifiedErrorId | Should -Be 'TruckOverloaded,Test-ScoutTruckLoad'
        }
    }

    It 'says how many kg the load is overweight' {
        # A small truck for 735 kg: 11 tents of 70 kg are 770 kg.
        Initialize-TestTruck -MaxLoadKg 735

        $check = Invoke-TestLoad -Need (New-TestNeed -ItemName 'Patrouilletent' -Quantity 11)

        $check.Result[0].OverweightKg | Should -Be 35
        $check.Errors[0].Exception.Message | Should -Match '35 kg overweight'
    }

    It 'has 0 kg overweight when the load fits' {
        $check = Invoke-TestLoad -Need (New-TestNeed -ItemName 'Patrouilletent' -Quantity 100)

        $check.Result[0].OverweightKg | Should -Be 0
    }

    It 'uses -MaxLoadKg instead of the configuration, without changing it' {
        Initialize-TestTruck -MaxLoadKg 735

        $result = New-TestNeed -ItemName 'Patrouilletent' -Quantity 11 | Test-ScoutTruckLoad -MaxLoadKg 12000

        $result.MaxLoadKg | Should -Be 12000
        $result.Status | Should -Be 'OK'
        (Get-ScoutConfiguration).Truck.MaxLoadKg | Should -Be 735
    }

    It 'does not round before comparing: 1000.01 kg is too heavy for 1000 kg' {
        Initialize-TestTruck -MaxLoadKg 1000

        $check = Invoke-TestLoad -Need (New-TestNeed -ItemName 'Haring' -Quantity 100001)

        $check.Result[0].TotalWeightKg | Should -Be 1000.01d
        $check.Result[0].Status | Should -Be 'TOO HEAVY'
    }

    It 'does not call exactly 100% too heavy because of a rounding error' {
        # With doubles, 3 x 0.1 is slightly more than 0.3.
        Initialize-TestTruck -MaxLoadKg 0.3

        $check = Invoke-TestLoad -Need (New-TestNeed -ItemName 'Touw' -Quantity 3)

        $check.Result[0].LoadPercent | Should -Be 100
        $check.Result[0].Status | Should -Be 'WARNING'
    }

    It 'takes the maximum and the warning threshold from the configuration' {
        Initialize-TestTruck -MaxLoadKg 14000 -WarningThresholdPercent 50

        $check = Invoke-TestLoad -Need (New-TestNeed -ItemName 'Patrouilletent' -Quantity 100)

        $check.Result[0].MaxLoadKg | Should -Be 14000
        $check.Result[0].LoadPercent | Should -Be 50
        $check.Result[0].Status | Should -Be 'WARNING'
    }
}

Describe 'Test-ScoutTruckLoad: the truck rented for an activity' {

    BeforeEach {
        Initialize-TestTruck -MaxLoadKg 735
        $null = New-ScoutBranch -Name 'Wouters'
        $null = New-ScoutActivity -Name 'Zomerkamp 2027' -StartDate '2027-07-21' -EndDate '2027-07-31' -Branch 'Wouters' -MaxLoadKg 3500
        $null = New-ScoutActivity -Name 'Weekend maart' -StartDate '2027-03-05' -EndDate '2027-03-07' -Branch 'Wouters'
    }

    It 'uses the truck of each activity, and the configuration for an activity without one' {
        $check = Invoke-TestLoad -Need @(
            New-TestNeed -ItemName 'Patrouilletent' -Quantity 11 -Activity 'Zomerkamp 2027'
            New-TestNeed -ItemName 'Patrouilletent' -Quantity 11 -Activity 'Weekend maart'
        )

        $check.Result.MaxLoadKg | Should -Be @(3500, 735)
        $check.Result.Status | Should -Be @('OK', 'TOO HEAVY')
    }

    It 'uses a truck that is changed later with Set-ScoutActivity' {
        Set-ScoutActivity -Name 'Weekend maart' -MaxLoadKg 1200

        $check = Invoke-TestLoad -Need (New-TestNeed -ItemName 'Patrouilletent' -Quantity 11 -Activity 'Weekend maart')

        $check.Result[0].MaxLoadKg | Should -Be 1200
        $check.Result[0].Status | Should -Be 'OK'
    }

    It 'goes back to the configuration with Set-ScoutActivity -MaxLoadKg 0' {
        Set-ScoutActivity -Name 'Zomerkamp 2027' -MaxLoadKg 0

        (Get-ScoutActivity -Name 'Zomerkamp 2027').MaxLoadKg | Should -BeNullOrEmpty
        $check = Invoke-TestLoad -Need (New-TestNeed -ItemName 'Patrouilletent' -Quantity 1)
        $check.Result[0].MaxLoadKg | Should -Be 735
    }

    It 'keeps the truck when something else of the activity changes' {
        Set-ScoutActivity -Name 'Zomerkamp 2027' -Location 'Ardennen'

        (Get-ScoutActivity -Name 'Zomerkamp 2027').MaxLoadKg | Should -Be 3500
    }

    It 'lets -MaxLoadKg go before the truck of the activity' {
        $result = New-TestNeed -ItemName 'Patrouilletent' -Quantity 11 | Test-ScoutTruckLoad -MaxLoadKg 12000

        $result.MaxLoadKg | Should -Be 12000
    }

    It 'still reads activities that were saved without MaxLoadKg' {
        $path = Join-Path (Get-ScoutConfiguration).Paths.Data 'activities.json'
        '[{ "Name": "Oud kamp", "StartDate": "2026-07-21", "EndDate": "2026-07-31", "Location": "", "Branches": ["Wouters"] }]' |
            Set-Content -LiteralPath $path -Encoding UTF8

        $check = Invoke-TestLoad -Need (New-TestNeed -ItemName 'Patrouilletent' -Quantity 1 -Activity 'Oud kamp')

        $check.Result[0].MaxLoadKg | Should -Be 735
    }
}

Describe 'Test-ScoutTruckLoad: total weight' {

    BeforeEach {
        Initialize-TestTruck
    }

    It 'adds up quantity x weight from the catalogue, ignoring case' {
        $check = Invoke-TestLoad -Need @(
            New-TestNeed -ItemName 'Patrouilletent' -Quantity 3
            New-TestNeed -ItemName 'tent 6P' -Quantity 4
        )

        $check.Result | Should -HaveCount 1
        $check.Result[0].PSObject.TypeNames | Should -Contain 'ScoutAutomation.TruckLoad'
        $check.Result[0].TotalWeightKg | Should -Be 284 -Because '3 x 70 kg + 4 x 18.5 kg = 284 kg'
    }

    It 'checks every activity as a separate load, also the one without an activity' {
        $check = Invoke-TestLoad -Need @(
            New-TestNeed -ItemName 'Patrouilletent' -Quantity 101 -Activity 'Zomerkamp 2027'
            New-TestNeed -ItemName 'Patrouilletent' -Quantity 60 -Activity 'Weekend maart'
            New-TestNeed -ItemName 'Patrouilletent' -Quantity 50 -Activity ''
        )

        $check.Result.Status | Should -Be @('TOO HEAVY', 'OK', 'OK')
        $check.Result.TotalWeightKg | Should -Be @(7070, 4200, 3500)
        $check.Errors | Should -HaveCount 1
    }

    It 'gives an error and no result for an activity with an item that is not in the catalogue' {
        $check = Invoke-TestLoad -Need @(
            New-TestNeed -ItemName 'Patrouilletent' -Quantity 1 -Activity 'Zomerkamp 2027'
            New-TestNeed -ItemName 'Onbekend' -Quantity 1 -Activity 'Zomerkamp 2027'
            New-TestNeed -ItemName 'Patrouilletent' -Quantity 1 -Activity 'Weekend maart'
        )

        $check.Result.Activity | Should -Be @('Weekend maart')
        $check.Errors | Should -HaveCount 1
        $check.Errors[0].FullyQualifiedErrorId | Should -Be 'ItemNotFound,Test-ScoutTruckLoad'
        $check.Errors[0].Exception.Message | Should -Match 'Onbekend'
    }

    It 'returns nothing and no error when nothing is needed' {
        $result = @(Test-ScoutTruckLoad -InputObject @() -ErrorVariable problems)

        $result | Should -HaveCount 0
        $problems | Should -HaveCount 0
    }

    It 'works on the real output of Merge-ScoutRequest' {
        $requests = foreach ($request in @(@('Wouters', 95), @('Jonggivers', 40))) {
            [pscustomobject]@{
                PSTypeName  = 'ScoutAutomation.Request'
                Branch      = $request[0]
                Activity    = 'Zomerkamp 2027'
                FileName    = "$($request[0]).csv"
                SubmittedAt = [datetime]'2027-06-01 10:00'
                Lines       = @([pscustomobject]@{ Branch = $request[0]; ItemName = 'Patrouilletent'; Quantity = $request[1]; LineNumber = 2 })
            }
        }

        $check = Invoke-TestLoad -Need @($requests | Merge-ScoutRequest)

        $check.Result[0].TotalWeightKg | Should -Be 6650 -Because 'the highest request counts (95 tents), not the sum (135)'
        $check.Result[0].Status | Should -Be 'WARNING'
    }

    It 'stops with a clear error when the catalogue file is missing' {
        Remove-Item -LiteralPath (Join-Path (Get-ScoutConfiguration).Paths.Data 'catalog.json')

        { New-TestNeed -ItemName 'Patrouilletent' -Quantity 1 | Test-ScoutTruckLoad } |
            Should -Throw -ErrorId 'DataFileNotFound,Test-ScoutTruckLoad'
    }
}
