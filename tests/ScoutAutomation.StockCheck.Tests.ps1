#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
<#
    Pester tests for checking the combined need against the stock (Test-ScoutStock).

    Run from the repository root:
        Invoke-Pester -Path .\tests -Output Detailed

    Every test works in its own data folder in TestDrive with a real stock.json:
    Schild 8, Tent 6p 6, and no stock record for Slaapmat (never counted).
    The real data in data/ is never touched.
#>
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '',
    Justification = 'Pester: variables from BeforeEach are used in It blocks.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
    Justification = 'Test helpers that only work in TestDrive or in memory.')]
param()

BeforeAll {
    $modulePath = "$PSScriptRoot/../src/ScoutAutomation/ScoutAutomation.psd1"
    Import-Module -Name $modulePath -Force

    # Creates a configuration with its own data folder, fills the catalogue and the stock,
    # and returns the path to stock.json.
    function New-TestStock {
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().Guid)
        $null = New-Item -Path $root -ItemType Directory
        $configPath = Join-Path -Path $root -ChildPath 'config.json'

        @{
            Paths   = @{ Data = './data' }
            Truck   = @{ MaxLoadKg = 1000; WarningThresholdPercent = 90 }
            Storage = @{ LockTimeoutSeconds = 1 }
        } | ConvertTo-Json -Depth 3 | Set-Content -Path $configPath -Encoding UTF8

        Import-ScoutConfiguration -Path $configPath
        Initialize-ScoutDataStore
        $null = New-ScoutItem -Name 'Schild' -WeightKg 1.2
        $null = New-ScoutItem -Name 'Tent 6p' -WeightKg 18.5
        $null = New-ScoutItem -Name 'Slaapmat' -WeightKg 0.8
        Set-ScoutStock -ItemName 'Schild' -Quantity 8
        Set-ScoutStock -ItemName 'Tent 6p' -Quantity 6

        Join-Path -Path $root -ChildPath 'data/stock.json'
    }

    # Builds one line of combined need, as Merge-ScoutRequest returns it.
    function New-TestNeed {
        param(
            [string] $ItemName,
            [int] $Quantity,
            [string] $Activity = 'Zomerkamp 2027',
            [string[]] $HighestRequestBy = @('Wouters')
        )
        [pscustomobject]@{
            PSTypeName       = 'ScoutAutomation.MergedRequestLine'
            Activity         = $Activity
            ItemName         = $ItemName
            Quantity         = $Quantity
            HighestRequestBy = $HighestRequestBy
        }
    }
}

AfterAll {
    Remove-Module -Name ScoutAutomation -Force -ErrorAction SilentlyContinue
}

Describe 'Test-ScoutStock: shortage per activity' {

    BeforeEach {
        $stockPath = New-TestStock
    }

    It 'calculates the shortage as needed minus stock, never below 0' {
        $need = @(
            New-TestNeed -ItemName 'Schild' -Quantity 6
            New-TestNeed -ItemName 'Tent 6p' -Quantity 8
            New-TestNeed -ItemName 'Slaapmat' -Quantity 10
        )

        $result = @($need | Test-ScoutStock)

        $result.Count | Should -Be 3
        $result[0].PSObject.TypeNames | Should -Contain 'ScoutAutomation.StockCheck'

        $result[0].ItemName | Should -Be 'Schild'
        $result[0].Needed | Should -Be 6
        $result[0].InStock | Should -Be 8
        $result[0].Shortage | Should -Be 0 -Because 'more in stock than needed is no shortage, not -2'

        $result[1].ItemName | Should -Be 'Tent 6p'
        $result[1].InStock | Should -Be 6
        $result[1].Shortage | Should -Be 2

        $result[2].ItemName | Should -Be 'Slaapmat'
        $result[2].InStock | Should -Be 0 -Because 'an item without a stock record counts as 0'
        $result[2].Shortage | Should -Be 10
    }

    It 'passes on the activity and the branches from Merge-ScoutRequest' {
        $need = New-TestNeed -ItemName 'Tent 6p' -Quantity 8 -HighestRequestBy 'Jonggivers', 'Wouters'

        $result = @($need | Test-ScoutStock)

        $result[0].Activity | Should -Be 'Zomerkamp 2027'
        $result[0].HighestRequestBy | Should -Be @('Jonggivers', 'Wouters')
    }

    It 'compares every activity with the full stock' {
        $need = @(
            New-TestNeed -ItemName 'Tent 6p' -Quantity 8 -Activity 'Zomerkamp 2027'
            New-TestNeed -ItemName 'Tent 6p' -Quantity 5 -Activity 'Weekend maart'
        )

        $result = @($need | Test-ScoutStock)

        $result[0].Shortage | Should -Be 2
        $result[1].InStock | Should -Be 6 -Because 'material comes back after the camp, so the weekend starts from the full stock'
        $result[1].Shortage | Should -Be 0
    }

    It 'only reads: the stock is not changed' {
        $hashBefore = (Get-FileHash -LiteralPath $stockPath).Hash

        $null = @(
            New-TestNeed -ItemName 'Schild' -Quantity 6
            New-TestNeed -ItemName 'Tent 6p' -Quantity 8
        ) | Test-ScoutStock

        (Get-FileHash -LiteralPath $stockPath).Hash | Should -Be $hashBefore
        (Get-ScoutStock -ItemName 'Schild').Quantity | Should -Be 8
        (Get-ScoutStock -ItemName 'Tent 6p').Quantity | Should -Be 6
    }

    It 'returns nothing and no error when nothing is needed' {
        $fromPipeline = @(@() | Test-ScoutStock -ErrorVariable pipelineErrors)
        $fromParameter = @(Test-ScoutStock -InputObject @() -ErrorVariable parameterErrors)

        $fromPipeline.Count | Should -Be 0
        $fromParameter.Count | Should -Be 0
        $pipelineErrors.Count | Should -Be 0
        $parameterErrors.Count | Should -Be 0
    }

    It 'works on the real output of Merge-ScoutRequest' {
        $wouters = [pscustomobject]@{
            PSTypeName  = 'ScoutAutomation.Request'
            Branch      = 'Wouters'
            Activity    = 'Zomerkamp 2027'
            SubmittedAt = [datetime]'2027-06-01 10:00'
            Lines       = @([pscustomobject]@{ Branch = 'Wouters'; ItemName = 'Tent 6p'; Quantity = 8; LineNumber = 2 })
        }
        $jonggivers = [pscustomobject]@{
            PSTypeName  = 'ScoutAutomation.Request'
            Branch      = 'Jonggivers'
            Activity    = 'Zomerkamp 2027'
            SubmittedAt = [datetime]'2027-06-02 10:00'
            Lines       = @([pscustomobject]@{ Branch = 'Jonggivers'; ItemName = 'Tent 6p'; Quantity = 3; LineNumber = 2 })
        }

        $result = @($wouters, $jonggivers | Merge-ScoutRequest | Test-ScoutStock)

        $result.Count | Should -Be 1
        $result[0].Needed | Should -Be 8 -Because 'Merge-ScoutRequest takes the highest request (8), not the sum (11)'
        $result[0].Shortage | Should -Be 2
        $result[0].HighestRequestBy | Should -Be @('Wouters')
    }

    It 'stops with a clear error when the stock file is missing' {
        Remove-Item -LiteralPath $stockPath

        { New-TestNeed -ItemName 'Schild' -Quantity 6 | Test-ScoutStock } |
            Should -Throw -ErrorId 'DataFileNotFound,Test-ScoutStock'
    }
}
