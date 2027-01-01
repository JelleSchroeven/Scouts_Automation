#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
<#
    Pester tests for the reports (Export-ScoutReport).

    Run from the repository root:
        Invoke-Pester -Path .\tests\ScoutAutomation.Reports.Tests.ps1 -Output Detailed

    Every test writes to its own folder in TestDrive. The real reports/ is never touched.
#>
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '',
    Justification = 'Pester: variables from BeforeEach are used in It blocks.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
    Justification = 'Test helpers that only work in TestDrive or in memory.')]
param()

BeforeAll {
    $modulePath = "$PSScriptRoot/../src/ScoutAutomation/ScoutAutomation.psd1"
    Import-Module -Name $modulePath -Force

    # Loads a configuration with its own folders and returns the path of the report folder.
    function Initialize-TestReport {
        param([switch] $WithoutReports)
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().Guid)
        $null = New-Item -Path $root -ItemType Directory
        $paths = @{ Data = './data' }
        if (-not $WithoutReports) {
            $paths.Reports = './reports'
        }
        $configPath = Join-Path -Path $root -ChildPath 'config.json'
        @{ Paths = $paths; Truck = @{ MaxLoadKg = 735 } } | ConvertTo-Json -Depth 3 |
            Set-Content -LiteralPath $configPath -Encoding UTF8

        Import-ScoutConfiguration -Path $configPath
        Initialize-ScoutDataStore
        Join-Path -Path $root -ChildPath 'reports'
    }

    # Builds one line of combined need, as Merge-ScoutRequest returns it.
    function New-TestNeed {
        param(
            [string] $ItemName = 'Schild',
            [int] $Quantity = 6,
            [string] $Activity = 'Zomerkamp 2027',
            [string[]] $RequestedBy = @('Wouters')
        )
        [pscustomobject]@{
            PSTypeName       = 'ScoutAutomation.MergedRequestLine'
            Activity         = $Activity
            ItemName         = $ItemName
            Quantity         = $Quantity
            HighestRequestBy = @($RequestedBy[0])
            RequestedBy      = $RequestedBy
        }
    }

    # The names of the files in the report folder, sorted.
    function Get-TestFileName {
        param([string] $Folder)
        @(Get-ChildItem -LiteralPath $Folder | ForEach-Object Name | Sort-Object)
    }
}

AfterAll {
    Remove-Module -Name ScoutAutomation -Force -ErrorAction SilentlyContinue
}

Describe 'Export-ScoutReport: checklist' {

    BeforeEach {
        $folder = Initialize-TestReport
    }

    It 'has a box to tick, the quantity and all branches for every item' {
        $result = @(
            New-TestNeed -ItemName 'Schild' -Quantity 6 -RequestedBy 'Jonggivers', 'Wouters'
            New-TestNeed -ItemName 'Tent 6p' -Quantity 2
        ) | Export-ScoutReport -WarningVariable warnings

        $warnings | Should -HaveCount 0
        $result.Path | Should -Be (Join-Path $folder 'checklist_Zomerkamp 2027.csv')
        $result.Report | Should -Be 'Checklist'
        $lines = @(Get-Content -LiteralPath $result.Path)
        $lines | Should -Be @(
            '"Afgevinkt";"Artikel";"Aantal";"Takken"'
            '"[ ]";"Schild";"6";"Jonggivers, Wouters"'
            '"[ ]";"Tent 6p";"2";"Wouters"'
        )
    }

    It 'works on the real output of Merge-ScoutRequest' {
        $requests = foreach ($request in @(@('Wouters', 6), @('Jonggivers', 4))) {
            [pscustomobject]@{
                PSTypeName  = 'ScoutAutomation.Request'
                Branch      = $request[0]
                Activity    = 'Zomerkamp 2027'
                FileName    = "$($request[0]).csv"
                SubmittedAt = [datetime]'2027-06-01 10:00'
                Lines       = @([pscustomobject]@{ Branch = $request[0]; ItemName = 'Schild'; Quantity = $request[1]; LineNumber = 2 })
            }
        }

        $result = $requests | Merge-ScoutRequest | Export-ScoutReport

        $row = Import-Csv -LiteralPath $result.Path -Delimiter ';'
        $row.Aantal | Should -Be '6'
        $row.Takken | Should -Be 'Jonggivers, Wouters' -Because 'the Jonggivers need it too, although they asked for less'
    }

    It 'keeps accents correct with UTF-8 and a BOM' {
        $result = New-TestNeed -ItemName 'Sjorpaal coördinatie é' -Activity 'Kamp Bütgenbach' | Export-ScoutReport

        [System.IO.File]::ReadAllBytes($result.Path)[0..2] | Should -Be @(0xEF, 0xBB, 0xBF) -Because 'Excel needs the BOM'
        (Import-Csv -LiteralPath $result.Path -Delimiter ';').Artikel | Should -BeExactly 'Sjorpaal coördinatie é'
        Get-TestFileName $folder | Should -BeExactly @('checklist_Kamp Bütgenbach.csv')
    }

    It 'overwrites the earlier report of the same activity' {
        $null = New-TestNeed -Quantity 6 | Export-ScoutReport
        $result = New-TestNeed -Quantity 9 | Export-ScoutReport

        Get-TestFileName $folder | Should -HaveCount 1
        (Import-Csv -LiteralPath $result.Path -Delimiter ';').Aantal | Should -Be '9'
    }
}

Describe 'Export-ScoutReport: file names' {

    BeforeEach {
        $folder = Initialize-TestReport
    }

    It 'writes one file per activity, also for requests without an activity' {
        $null = @(
            New-TestNeed -Activity 'Zomerkamp 2027'
            New-TestNeed -Activity ''
            New-TestNeed -Activity '(zonder activiteit)'
        ) | Export-ScoutReport

        $names = Get-TestFileName $folder
        $names | Should -HaveCount 3
        $names | Should -Contain 'checklist_Zomerkamp 2027.csv'
        $names | Should -Contain 'checklist (zonder activiteit).csv'
        $names | Should -Contain 'checklist_(zonder activiteit).csv'
    }

    It 'gives activities that look alike different names' {
        $null = 'Kamp A/B', 'Kamp A:B', 'Kamp A%2FB', 'Kamp A-B' |
            ForEach-Object { New-TestNeed -Activity $_ } | Export-ScoutReport

        $names = Get-TestFileName $folder
        $names | Should -HaveCount 4
        $names | Should -Contain 'checklist_Kamp A%2FB.csv'
        $names | Should -Contain 'checklist_Kamp A%3AB.csv'
        $names | Should -Contain 'checklist_Kamp A%252FB.csv'
        $names | Should -Contain 'checklist_Kamp A-B.csv'
    }

    It 'replaces every character that Windows does not allow' {
        $result = New-TestNeed -Activity 'a\b/c:d*e?f"g<h>i|j' | Export-ScoutReport

        Test-Path -LiteralPath $result.Path | Should -BeTrue
        Get-TestFileName $folder | Should -Be @('checklist_a%5Cb%2Fc%3Ad%2Ae%3Ff%22g%3Ch%3Ei%7Cj.csv')
    }

    It 'does not treat [ and ] as wildcards, also when overwriting' {
        # As a wildcard, 'Kamp [12]' would match 'Kamp 1'.
        $null = New-TestNeed -Activity 'Kamp 1' -Quantity 1 | Export-ScoutReport
        $null = New-TestNeed -Activity 'Kamp [12]' -Quantity 2 | Export-ScoutReport
        $null = New-TestNeed -Activity 'Kamp [12]' -Quantity 3 | Export-ScoutReport

        Get-TestFileName $folder | Should -HaveCount 2
        (Import-Csv -LiteralPath (Join-Path $folder 'checklist_Kamp 1.csv') -Delimiter ';').Aantal | Should -Be '1'
        (Import-Csv -LiteralPath (Join-Path $folder 'checklist_Kamp [12].csv') -Delimiter ';').Aantal | Should -Be '3'
    }
}

Describe 'Export-ScoutReport: writing' {

    It 'writes nothing with -WhatIf, also no folder' {
        $folder = Initialize-TestReport

        $result = New-TestNeed | Export-ScoutReport -WhatIf

        $result | Should -BeNullOrEmpty
        Test-Path -LiteralPath $folder | Should -BeFalse
    }

    It 'stops with a clear error when Paths.Reports is missing' {
        $null = Initialize-TestReport -WithoutReports

        { New-TestNeed | Export-ScoutReport } | Should -Throw -ErrorId 'FolderNotConfigured,Export-ScoutReport'
    }

    It 'returns nothing and no error when nothing is needed' {
        $folder = Initialize-TestReport

        $result = @(@() | Export-ScoutReport -ErrorVariable problems) + @(Export-ScoutReport -InputObject @() -ErrorVariable +problems)

        $result | Should -HaveCount 0
        $problems | Should -HaveCount 0
        Test-Path -LiteralPath $folder | Should -BeFalse
    }

    Context 'when a report is open in Excel' {

        BeforeEach {
            $folder = Initialize-TestReport
            # 'A kamp' comes first, so the other report has to be written after the failure.
            $need = @(
                New-TestNeed -Activity 'A kamp' -Quantity 9
                New-TestNeed -Activity 'B kamp' -Quantity 9
            )
            $locked = (New-TestNeed -Activity 'A kamp' -Quantity 1 | Export-ScoutReport).Path
            # Like Excel: others can read the file, but not write to it.
            $stream = [System.IO.File]::Open($locked, 'Open', 'Read', 'Read')
        }

        AfterEach {
            $stream.Dispose()
        }

        It 'gives an error with the file name and still writes the other reports' {
            $result = @($need | Export-ScoutReport -ErrorVariable problems -ErrorAction SilentlyContinue)

            $result.Activity | Should -Be @('B kamp')
            Test-Path -LiteralPath (Join-Path $folder 'checklist_B kamp.csv') | Should -BeTrue
            (Import-Csv -LiteralPath $locked -Delimiter ';').Aantal | Should -Be '1' -Because 'the open report stays as it was'
            # -ErrorVariable also holds the .NET error that the function already caught.
            $reported = @($problems | Where-Object { $_.FullyQualifiedErrorId -eq 'ReportWriteFailed,Export-ScoutReport' })
            $reported | Should -HaveCount 1
            $reported[0].Exception.Message | Should -Match 'checklist_A kamp\.csv.*close it and run again'
        }

        It 'writes the other reports before it stops with -ErrorAction Stop' {
            { $need | Export-ScoutReport -ErrorAction Stop } | Should -Throw -ErrorId 'ReportWriteFailed,Export-ScoutReport'

            Test-Path -LiteralPath (Join-Path $folder 'checklist_B kamp.csv') | Should -BeTrue
        }
    }
}
