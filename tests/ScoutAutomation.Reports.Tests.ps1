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

BeforeDiscovery {
    # The tests that create a real PDF are skipped if the module is not installed.
    $hasPdfModule = @(Get-Module -Name PSWriteOffice -ListAvailable | Where-Object Version -eq '4.1.0').Count -gt 0
}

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

    # Replaces the real PDF by a CSV file with the same name. That way the tests are fast, do
    # not need PSWriteOffice, and can read the rows of the shopping list.
    function Initialize-TestPdfMock {
        Mock -ModuleName ScoutAutomation -CommandName Import-Module
        Mock -ModuleName ScoutAutomation -CommandName New-ScoutReportPdf -MockWith {
            $csv = $Row | Select-Object -Property @($Column.Keys) | ConvertTo-Csv -Delimiter ';' | Where-Object { $_ -notlike '#TYPE*' }
            [System.IO.File]::WriteAllText($Path, ($csv -join "`r`n"), [System.Text.UTF8Encoding]::new($true))
        }
    }

    # The rows of a shopping list that was written by the mock.
    function Import-TestShoppingList {
        param([string] $Folder, [string] $Activity = 'Zomerkamp 2027')
        @(Import-Csv -LiteralPath (Join-Path $Folder "boodschappenlijst_$Activity.pdf") -Delimiter ';')
    }
}

AfterAll {
    Remove-Module -Name ScoutAutomation -Force -ErrorAction SilentlyContinue
}

Describe 'Export-ScoutReport: checklist' {

    BeforeAll {
        Initialize-TestPdfMock
    }

    BeforeEach {
        $folder = Initialize-TestReport
    }

    It 'has a box to tick, the quantity and all branches for every item' {
        $result = @(
            New-TestNeed -ItemName 'Schild' -Quantity 6 -RequestedBy 'Jonggivers', 'Wouters'
            New-TestNeed -ItemName 'Tent 6p' -Quantity 2
        ) | Export-ScoutReport -WarningVariable warnings | Where-Object Report -eq 'Checklist'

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

        $result = $requests | Merge-ScoutRequest | Export-ScoutReport | Where-Object Report -eq 'Checklist'

        $row = Import-Csv -LiteralPath $result.Path -Delimiter ';'
        $row.Aantal | Should -Be '6'
        $row.Takken | Should -Be 'Jonggivers, Wouters' -Because 'the Jonggivers need it too, although they asked for less'
    }

    It 'keeps accents correct with UTF-8 and a BOM' {
        $result = New-TestNeed -ItemName 'Sjorpaal coördinatie é' -Activity 'Kamp Bütgenbach' | Export-ScoutReport | Where-Object Report -eq 'Checklist'

        [System.IO.File]::ReadAllBytes($result.Path)[0..2] | Should -Be @(0xEF, 0xBB, 0xBF) -Because 'Excel needs the BOM'
        (Import-Csv -LiteralPath $result.Path -Delimiter ';').Artikel | Should -BeExactly 'Sjorpaal coördinatie é'
        Get-TestFileName $folder | Should -BeExactly @('boodschappenlijst_Kamp Bütgenbach.pdf', 'checklist_Kamp Bütgenbach.csv')
    }

    It 'overwrites the earlier report of the same activity' {
        $null = New-TestNeed -Quantity 6 | Export-ScoutReport
        $result = New-TestNeed -Quantity 9 | Export-ScoutReport

        Get-TestFileName $folder | Should -HaveCount 2
        $result | Should -HaveCount 2
        (Import-Csv -LiteralPath $result[0].Path -Delimiter ';').Aantal | Should -Be '9'
        (Import-TestShoppingList $folder).Nodig | Should -Be '9'
    }
}

Describe 'Export-ScoutReport: file names' {

    BeforeAll {
        Initialize-TestPdfMock
    }

    BeforeEach {
        $folder = Initialize-TestReport
    }

    It 'writes two files per activity, also for requests without an activity' {
        $null = @(
            New-TestNeed -Activity 'Zomerkamp 2027'
            New-TestNeed -Activity ''
            New-TestNeed -Activity '(zonder activiteit)'
        ) | Export-ScoutReport

        $names = Get-TestFileName $folder
        $names | Should -HaveCount 6
        $names | Should -Contain 'checklist_Zomerkamp 2027.csv'
        $names | Should -Contain 'checklist (zonder activiteit).csv'
        $names | Should -Contain 'checklist_(zonder activiteit).csv'
        $names | Should -Contain 'boodschappenlijst_Zomerkamp 2027.pdf'
        $names | Should -Contain 'boodschappenlijst (zonder activiteit).pdf'
        $names | Should -Contain 'boodschappenlijst_(zonder activiteit).pdf'
    }

    It 'gives activities that look alike different names' {
        $null = 'Kamp A/B', 'Kamp A:B', 'Kamp A%2FB', 'Kamp A-B' |
            ForEach-Object { New-TestNeed -Activity $_ } | Export-ScoutReport

        $names = Get-TestFileName $folder
        $names | Should -HaveCount 8
        $names | Should -Contain 'checklist_Kamp A%2FB.csv'
        $names | Should -Contain 'checklist_Kamp A%3AB.csv'
        $names | Should -Contain 'checklist_Kamp A%252FB.csv'
        $names | Should -Contain 'checklist_Kamp A-B.csv'
        $names | Should -Contain 'boodschappenlijst_Kamp A%2FB.pdf'
        $names | Should -Contain 'boodschappenlijst_Kamp A%3AB.pdf'
        $names | Should -Contain 'boodschappenlijst_Kamp A%252FB.pdf'
        $names | Should -Contain 'boodschappenlijst_Kamp A-B.pdf'
    }

    It 'replaces every character that Windows does not allow' {
        $result = New-TestNeed -Activity 'a\b/c:d*e?f"g<h>i|j' | Export-ScoutReport

        $result | Should -HaveCount 2
        $result | ForEach-Object { Test-Path -LiteralPath $_.Path | Should -BeTrue }
        Get-TestFileName $folder | Should -Be @('boodschappenlijst_a%5Cb%2Fc%3Ad%2Ae%3Ff%22g%3Ch%3Ei%7Cj.pdf', 'checklist_a%5Cb%2Fc%3Ad%2Ae%3Ff%22g%3Ch%3Ei%7Cj.csv')
    }

    It 'does not treat [ and ] as wildcards, also when overwriting' {
        # As a wildcard, 'Kamp [12]' would match 'Kamp 1'.
        $null = New-TestNeed -Activity 'Kamp 1' -Quantity 1 | Export-ScoutReport
        $null = New-TestNeed -Activity 'Kamp [12]' -Quantity 2 | Export-ScoutReport
        $null = New-TestNeed -Activity 'Kamp [12]' -Quantity 3 | Export-ScoutReport

        Get-TestFileName $folder | Should -HaveCount 4
        (Import-TestShoppingList $folder -Activity 'Kamp 1').Nodig | Should -Be '1'
        (Import-TestShoppingList $folder -Activity 'Kamp [12]').Nodig | Should -Be '3'
        (Import-Csv -LiteralPath (Join-Path $folder 'checklist_Kamp 1.csv') -Delimiter ';').Aantal | Should -Be '1'
        (Import-Csv -LiteralPath (Join-Path $folder 'checklist_Kamp [12].csv') -Delimiter ';').Aantal | Should -Be '3'
    }
}

Describe 'Export-ScoutReport: writing' {

    BeforeAll {
        Initialize-TestPdfMock
    }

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
            $locked = (New-TestNeed -Activity 'A kamp' -Quantity 1 | Export-ScoutReport | Where-Object Report -eq 'Checklist').Path
            # Like Excel: others can read the file, but not write to it.
            $stream = [System.IO.File]::Open($locked, 'Open', 'Read', 'Read')
        }

        AfterEach {
            $stream.Dispose()
        }

        It 'gives an error with the file name and still writes the other reports' {
            $result = @($need | Export-ScoutReport -ErrorVariable problems -ErrorAction SilentlyContinue)

            $result | ForEach-Object { "$($_.Activity): $($_.Report)" } |
                Should -Be @('A kamp: ShoppingList', 'B kamp: Checklist', 'B kamp: ShoppingList')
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

Describe 'ConvertTo-ScoutShoppingList: the rows of the shopping list' {

    BeforeAll {
        # Private function, so it has to be called inside the module.
        function ConvertTo-TestShoppingList {
            param([object[]] $StockCheck)
            InModuleScope -ModuleName ScoutAutomation -Parameters @{ StockCheck = $StockCheck } {
                param($StockCheck)
                ConvertTo-ScoutShoppingList -StockCheck $StockCheck
            }
        }
    }

    BeforeEach {
        $null = Initialize-TestReport
        $null = 'Tuinkaars', 'Gasfles 10kg vol', 'Gasfles 10kg leeg' | ForEach-Object { New-ScoutItem -Name $_ -WeightKg 1 }
    }

    It 'lists only the shortages, and an empty gas bottle never counts as a full one' {
        Set-ScoutStock -ItemName 'Tuinkaars' -Quantity 4
        Set-ScoutStock -ItemName 'Gasfles 10kg vol' -Quantity 0
        Set-ScoutStock -ItemName 'Gasfles 10kg leeg' -Quantity 3
        $check = @(
            New-TestNeed -ItemName 'Gasfles 10kg vol' -Quantity 2
            New-TestNeed -ItemName 'Tuinkaars' -Quantity 5
        ) | Test-ScoutStock

        $rows = @(ConvertTo-TestShoppingList -StockCheck $check)

        $rows | Should -HaveCount 2
        $rows[0].PSObject.Properties.Name | Should -Be @('Gekocht', 'Artikel', 'Nodig', 'In voorraad', 'Te kopen')
        $rows.Gekocht | Should -Be @('', '') -Because 'the leaders tick the box on paper'
        $rows.Artikel | Should -Be @('Gasfles 10kg vol', 'Tuinkaars')
        $rows.Nodig | Should -Be @(2, 5)
        $rows.'In voorraad' | Should -Be @(0, 4)
        $rows.'Te kopen' | Should -Be @(2, 1)
    }

    It 'leaves out an item that is exactly in stock' {
        Set-ScoutStock -ItemName 'Tuinkaars' -Quantity 5
        $check = @(
            New-TestNeed -ItemName 'Gasfles 10kg vol' -Quantity 2
            New-TestNeed -ItemName 'Tuinkaars' -Quantity 5
        ) | Test-ScoutStock

        $rows = @(ConvertTo-TestShoppingList -StockCheck $check)

        $rows.Artikel | Should -Be @('Gasfles 10kg vol')
    }

    It 'has to buy everything of an item that was never counted' {
        $check = New-TestNeed -ItemName 'Tuinkaars' -Quantity 5 | Test-ScoutStock

        $rows = @(ConvertTo-TestShoppingList -StockCheck $check)

        $rows | Should -HaveCount 1
        $rows[0].'In voorraad' | Should -Be 0
        $rows[0].'Te kopen' | Should -Be 5
    }

    It 'has one row "Niets te kopen" when nothing is short' {
        Set-ScoutStock -ItemName 'Tuinkaars' -Quantity 5
        $check = New-TestNeed -ItemName 'Tuinkaars' -Quantity 5 | Test-ScoutStock

        $rows = @(ConvertTo-TestShoppingList -StockCheck $check)

        $rows | Should -HaveCount 1
        $rows[0].Artikel | Should -Be 'Niets te kopen'
        $rows[0].'Te kopen' | Should -Be ''
    }

    It 'never says "Niets te kopen" without a stock check' {
        # Checked inside the module: InModuleScope puts its own name in the error code.
        InModuleScope ScoutAutomation {
            { ConvertTo-ScoutShoppingList -StockCheck @() } |
                Should -Throw -ErrorId 'ParameterArgumentValidationErrorEmptyArrayNotAllowed,ConvertTo-ScoutShoppingList'
        }
    }
}

Describe 'Export-ScoutReport: shopping list' {

    BeforeAll {
        Initialize-TestPdfMock
    }

    BeforeEach {
        $folder = Initialize-TestReport
        $stockPath = Join-Path (Split-Path $folder) 'data/stock.json'
        $null = 'Tuinkaars', 'Gasfles 10kg vol', 'Gasfles 10kg leeg' | ForEach-Object { New-ScoutItem -Name $_ -WeightKg 1 }
        Set-ScoutStock -ItemName 'Tuinkaars' -Quantity 4
        Set-ScoutStock -ItemName 'Gasfles 10kg vol' -Quantity 0
        Set-ScoutStock -ItemName 'Gasfles 10kg leeg' -Quantity 3
        $need = @(
            New-TestNeed -ItemName 'Gasfles 10kg vol' -Quantity 2
            New-TestNeed -ItemName 'Tuinkaars' -Quantity 5
        )
    }

    It 'lists what to buy, and the checklist keeps the full need' {
        $result = @($need | Export-ScoutReport)

        $result.Report | Should -Be @('Checklist', 'ShoppingList')
        $rows = Import-TestShoppingList $folder
        $rows | ForEach-Object { "$($_.Artikel): $($_.Nodig), $($_.'In voorraad'), $($_.'Te kopen')" } |
            Should -Be @('Gasfles 10kg vol: 2, 0, 2', 'Tuinkaars: 5, 4, 1')
        $checklist = Import-Csv -LiteralPath $result[0].Path -Delimiter ';'
        $checklist | ForEach-Object { "$($_.Artikel): $($_.Aantal)" } | Should -Be @('Gasfles 10kg vol: 2', 'Tuinkaars: 5')
    }

    It 'passes the title and the footer with the activity' {
        $null = @($need; New-TestNeed -Activity '') | Export-ScoutReport

        Should -Invoke -ModuleName ScoutAutomation -CommandName New-ScoutReportPdf -Times 1 -Exactly -ParameterFilter {
            $Title -eq 'Boodschappenlijst - Zomerkamp 2027' -and $Footer -eq 'Zomerkamp 2027'
        }
        Should -Invoke -ModuleName ScoutAutomation -CommandName New-ScoutReportPdf -Times 1 -Exactly -ParameterFilter {
            $Title -eq 'Boodschappenlijst - (zonder activiteit)' -and $Footer -eq '(zonder activiteit)'
        }
    }

    It 'does not change the stock' {
        $before = [System.IO.File]::ReadAllText($stockPath)

        $null = $need | Export-ScoutReport

        [System.IO.File]::ReadAllText($stockPath) | Should -BeExactly $before
    }

    It 'replaces an older list by "Niets te kopen" when nothing is short anymore' {
        $null = $need | Export-ScoutReport
        Set-ScoutStock -ItemName 'Tuinkaars' -Quantity 5
        Set-ScoutStock -ItemName 'Gasfles 10kg vol' -Quantity 2

        $null = $need | Export-ScoutReport

        (Import-TestShoppingList $folder).Artikel | Should -Be @('Niets te kopen')
    }

    It 'gives every activity its own list, each compared with the full stock' {
        $null = @(
            New-TestNeed -Activity 'A kamp' -ItemName 'Tuinkaars' -Quantity 5
            New-TestNeed -Activity 'B kamp' -ItemName 'Tuinkaars' -Quantity 7
            New-TestNeed -Activity 'C kamp' -ItemName 'Tuinkaars' -Quantity 4
        ) | Export-ScoutReport

        (Import-TestShoppingList $folder -Activity 'A kamp').'Te kopen' | Should -Be '1'
        (Import-TestShoppingList $folder -Activity 'B kamp').'Te kopen' | Should -Be '3'
        (Import-TestShoppingList $folder -Activity 'C kamp').Artikel | Should -Be 'Niets te kopen'
    }

    It 'still writes the checklists when a shopping list is open in another program' {
        $null = New-TestNeed -Quantity 1 | Export-ScoutReport
        $stream = [System.IO.File]::Open((Join-Path $folder 'boodschappenlijst_Zomerkamp 2027.pdf'), 'Open', 'Read', 'Read')
        try {
            $result = @($need | Export-ScoutReport -ErrorVariable problems -ErrorAction SilentlyContinue)
        }
        finally {
            $stream.Dispose()
        }

        $result.Report | Should -Be @('Checklist')
        (Import-Csv -LiteralPath $result[0].Path -Delimiter ';').Aantal | Should -Be @('2', '5')
        $reported = @($problems | Where-Object { $_.FullyQualifiedErrorId -eq 'ReportWriteFailed,Export-ScoutReport' })
        $reported | Should -HaveCount 1
        $reported[0].Exception.Message | Should -Match 'boodschappenlijst_Zomerkamp 2027\.pdf'
    }

    It 'writes the checklist but no shopping list when stock.json is <Problem>' -TestCases @(
        @{ Problem = 'missing' }
        @{ Problem = 'not valid JSON' }
    ) {
        if ($Problem -eq 'missing') {
            Remove-Item -LiteralPath $stockPath
        }
        else {
            [System.IO.File]::WriteAllText($stockPath, '[{ broken')
        }

        { $need | Export-ScoutReport -ErrorAction Stop } | Should -Throw -ErrorId 'StockCheckFailed,Export-ScoutReport'

        Get-TestFileName $folder | Should -Be @('checklist_Zomerkamp 2027.csv')
    }

    It 'writes the checklist and gives the install command when PSWriteOffice is missing' {
        Mock -ModuleName ScoutAutomation -CommandName Import-Module -MockWith { throw 'not installed' }

        $result = @($need | Export-ScoutReport -ErrorVariable problems -ErrorAction SilentlyContinue)

        $result.Report | Should -Be @('Checklist')
        Get-TestFileName $folder | Should -Be @('checklist_Zomerkamp 2027.csv')
        $reported = @($problems | Where-Object { $_.FullyQualifiedErrorId -eq 'PdfModuleMissing,Export-ScoutReport' })
        $reported | Should -HaveCount 1
        $reported[0].Exception.Message | Should -Match 'Install-Module PSWriteOffice -RequiredVersion 4\.1\.0 -Scope CurrentUser'
    }
}

Describe 'Export-ScoutReport: a real PDF' -Skip:(-not $hasPdfModule) {

    BeforeEach {
        $folder = Initialize-TestReport
        # A temporary folder of our own, to check that nothing stays behind.
        $tempFolder = Join-Path (Split-Path $folder) 'temp'
        $null = New-Item -Path $tempFolder -ItemType Directory
        $oldTmp = $env:TMP
        $oldTemp = $env:TEMP
        $env:TMP = $tempFolder
        $env:TEMP = $tempFolder
    }

    AfterEach {
        $env:TMP = $oldTmp
        $env:TEMP = $oldTemp
    }

    It 'writes a PDF and removes the temporary files' {
        $result = New-TestNeed -ItemName 'Sjorpaal é' -Activity 'Kamp Bütgenbach' | Export-ScoutReport | Where-Object Report -eq 'ShoppingList'

        $bytes = [System.IO.File]::ReadAllBytes($result.Path)
        [System.Text.Encoding]::ASCII.GetString($bytes, 0, 5) | Should -Be '%PDF-'
        @(Get-ChildItem -LiteralPath $tempFolder -Filter 'ScoutAutomation-*') | Should -HaveCount 0
    }

    It 'keeps the old PDF when it is open, and also removes the temporary files' {
        $null = New-Item -Path $folder -ItemType Directory
        $path = Join-Path $folder 'boodschappenlijst_Zomerkamp 2027.pdf'
        [System.IO.File]::WriteAllText($path, 'old')
        $stream = [System.IO.File]::Open($path, 'Open', 'Read', 'Read')
        try {
            { New-TestNeed | Export-ScoutReport -ErrorAction Stop } | Should -Throw -ErrorId 'ReportWriteFailed,Export-ScoutReport'
        }
        finally {
            $stream.Dispose()
        }

        [System.IO.File]::ReadAllText($path) | Should -Be 'old'
        @(Get-ChildItem -LiteralPath $tempFolder -Filter 'ScoutAutomation-*') | Should -HaveCount 0
    }
}
