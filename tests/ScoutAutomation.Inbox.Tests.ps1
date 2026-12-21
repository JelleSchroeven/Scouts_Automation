#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
<#
    Pester-tests voor het verwerken van de inbox (Receive-ScoutRequest): geldige aanvragen
    naar de map met verwerkte aanvragen, ongeldige naar quarantaine met een reden.

    Uitvoeren vanuit de root van de repository:
        Invoke-Pester -Path .\tests -Output Detailed

    Elke test werkt in een eigen map in TestDrive met eigen inbox, archief en quarantaine,
    die de gedeelde SMB-share nabootsen. De echte mappen worden nooit aangeraakt.
#>
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '',
    Justification = 'Pester: variabelen uit BeforeEach worden in It-blokken gebruikt.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
    Justification = 'Testhulpfuncties die enkel in TestDrive werken.')]
param()

BeforeAll {
    $modulePath = "$PSScriptRoot/../src/ScoutAutomation/ScoutAutomation.psd1"
    Import-Module -Name $modulePath -Force

    # Maakt een configuratie met data, inbox, archief en quarantaine en vult de gegevens.
    # Geeft een object terug met de volledige paden van de mappen.
    function New-TestShare {
        param(
            [switch] $SkipInitialize
        )
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().Guid)
        $null = New-Item -Path $root -ItemType Directory
        $configPath = Join-Path -Path $root -ChildPath 'config.json'

        @{
            Paths   = @{ Data = './data'; Inbox = './inbox'; Archive = './verwerkt'; Rejected = './quarantaine' }
            Truck   = @{ MaxLoadKg = 1000; WarningThresholdPercent = 90 }
            Storage = @{ LockTimeoutSeconds = 1 }
        } | ConvertTo-Json -Depth 3 | Set-Content -Path $configPath -Encoding UTF8

        Import-ScoutConfiguration -Path $configPath
        if (-not $SkipInitialize) {
            Initialize-ScoutDataStore
            'Wouters', 'Jonggivers', 'Kapoenen' | ForEach-Object { $null = New-ScoutBranch -Name $_ }
            $null = New-ScoutItem -Name 'Schild' -WeightKg 1.2
            $null = New-ScoutItem -Name 'Tent 6p' -WeightKg 18.5
        }

        [pscustomobject]@{
            Root     = $root
            Inbox    = Join-Path -Path $root -ChildPath 'inbox'
            Archive  = Join-Path -Path $root -ChildPath 'verwerkt'
            Rejected = Join-Path -Path $root -ChildPath 'quarantaine'
        }
    }

    function New-TestRequestFile {
        param(
            [string] $Folder,
            [string] $Name,
            [string[]] $Line
        )
        $path = Join-Path -Path $Folder -ChildPath $Name
        [System.IO.File]::WriteAllText($path, (($Line -join "`r`n") + "`r`n"), [System.Text.UTF8Encoding]::new($true))
        $path
    }
}

AfterAll {
    Remove-Module -Name ScoutAutomation -Force -ErrorAction SilentlyContinue
}

Describe 'Initialize-ScoutDataStore: mappen voor de aanvragen' {

    It 'maakt inbox, verwerkt en quarantaine aan' {
        $share = New-TestShare

        $share.Inbox | Should -Exist
        $share.Archive | Should -Exist
        $share.Rejected | Should -Exist
    }

    It 'maakt de mappen niet aan met -WhatIf' {
        $share = New-TestShare -SkipInitialize

        Initialize-ScoutDataStore -WhatIf

        $share.Inbox | Should -Not -Exist
        $share.Archive | Should -Not -Exist
        $share.Rejected | Should -Not -Exist
    }
}

Describe 'Receive-ScoutRequest' {

    BeforeEach {
        $share = New-TestShare
    }

    It 'verplaatst een geldige aanvraag naar verwerkt en geeft ze terug' {
        $null = New-TestRequestFile -Folder $share.Inbox -Name 'wouters.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6'

        $result = Receive-ScoutRequest

        $result | Should -HaveCount 1
        $result.PSObject.TypeNames | Should -Contain 'ScoutAutomation.InboxResult'
        $result.Status | Should -Be 'Processed'
        $result.Branch | Should -Be 'Wouters'
        $result.Reason | Should -BeNullOrEmpty
        $result.Request.Lines[0].Quantity | Should -Be 6

        Get-ChildItem -Path $share.Inbox | Should -HaveCount 0
        $archived = @(Get-ChildItem -Path $share.Archive)
        $archived | Should -HaveCount 1
        $archived[0].Name | Should -Match '^\d{8}-\d{6}_wouters\.csv$'
        $result.Destination | Should -Be $archived[0].FullName
        $result.Request.SourcePath | Should -Be $archived[0].FullName
    }

    It 'zet een ongeldige aanvraag in quarantaine met een redenbestand' {
        $null = New-TestRequestFile -Folder $share.Inbox -Name 'pioniers.csv' -Line 'Tak;Artikel;Aantal', 'Pioniers;Springkasteel;1'

        $result = Receive-ScoutRequest -WarningAction SilentlyContinue

        $result.Status | Should -Be 'Rejected'
        $result.Request | Should -BeNullOrEmpty
        $result.Reason | Should -BeLike "*tak 'Pioniers' bestaat niet*"
        $result.Reason | Should -BeLike "*'Springkasteel' staat niet in de catalogus*"

        Get-ChildItem -Path $share.Inbox | Should -HaveCount 0
        Get-ChildItem -Path $share.Archive | Should -HaveCount 0
        $quarantined = Get-ChildItem -Path $share.Rejected -Filter '*.csv'
        $quarantined | Should -HaveCount 1
        $reasonFile = "$($quarantined.FullName).reden.txt"
        $reasonFile | Should -Exist
        $reasonText = Get-Content -Path $reasonFile -Raw -Encoding UTF8
        $reasonText | Should -BeLike '*pioniers.csv*'
        $reasonText | Should -BeLike "*'Springkasteel' staat niet in de catalogus*"
    }

    It 'meldt een geweigerde aanvraag met een waarschuwing' {
        $null = New-TestRequestFile -Folder $share.Inbox -Name 'fout.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;veel'

        $warnings = $null
        $null = Receive-ScoutRequest -WarningVariable warnings -WarningAction SilentlyContinue

        $warnings | Should -HaveCount 1
        "$warnings" | Should -BeLike "*fout.csv*quarantaine*"
    }

    It 'verwerkt goede en foute bestanden in één keer' {
        $null = New-TestRequestFile -Folder $share.Inbox -Name 'wouters.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6'
        $null = New-TestRequestFile -Folder $share.Inbox -Name 'Jonggivers.csv' -Line 'Artikel;Aantal', 'Tent 6p;4'
        $null = New-TestRequestFile -Folder $share.Inbox -Name 'fout.csv' -Line 'Tak;Artikel', 'Wouters;Schild'

        $results = Receive-ScoutRequest -WarningAction SilentlyContinue

        $results | Should -HaveCount 3
        @($results | Where-Object Status -eq 'Processed').Branch | Sort-Object | Should -Be 'Jonggivers', 'Wouters'
        @($results | Where-Object Status -eq 'Rejected').FileName | Should -Be 'fout.csv'
        Get-ChildItem -Path $share.Inbox | Should -HaveCount 0
        Get-ChildItem -Path $share.Archive | Should -HaveCount 2
        Get-ChildItem -Path $share.Rejected -Filter '*.csv' | Should -HaveCount 1
    }

    It 'verplaatst en maakt niets aan met -WhatIf' {
        $null = New-TestRequestFile -Folder $share.Inbox -Name 'wouters.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6'
        $null = New-TestRequestFile -Folder $share.Inbox -Name 'fout.csv' -Line 'Tak;Artikel;Aantal', 'Pioniers;Schild;6'

        $results = Receive-ScoutRequest -WhatIf

        $results | Should -BeNullOrEmpty
        Get-ChildItem -Path $share.Inbox | Should -HaveCount 2
        Get-ChildItem -Path $share.Archive | Should -HaveCount 0
        Get-ChildItem -Path $share.Rejected | Should -HaveCount 0
    }

    It 'doet niets bij een lege inbox' {
        { Receive-ScoutRequest -ErrorAction Stop } | Should -Not -Throw
        Receive-ScoutRequest | Should -BeNullOrEmpty
    }

    It 'laat bestanden die geen CSV zijn in de inbox staan' {
        Set-Content -Path (Join-Path $share.Inbox 'leesmij.txt') -Value 'geen aanvraag'

        Receive-ScoutRequest | Should -BeNullOrEmpty
        Join-Path $share.Inbox 'leesmij.txt' | Should -Exist
    }

    It 'laat een bestand dat nog open staat in de inbox staan' {
        $path = New-TestRequestFile -Folder $share.Inbox -Name 'wouters.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6'
        $stream = [System.IO.File]::Open($path, 'Open', 'ReadWrite', 'None')
        try {
            $warnings = $null
            $results = Receive-ScoutRequest -WarningVariable warnings -WarningAction SilentlyContinue
        }
        finally {
            $stream.Dispose()
        }

        $results | Should -BeNullOrEmpty
        "$warnings" | Should -BeLike '*in gebruik*'
        $path | Should -Exist
        Get-ChildItem -Path $share.Rejected | Should -HaveCount 0
    }

    It 'overschrijft nooit een eerder verwerkt bestand met dezelfde naam' {
        Mock -ModuleName ScoutAutomation -CommandName Get-Date -MockWith { [datetime]'2026-12-21 09:30:00' }
        $null = New-Item -Path (Join-Path $share.Archive '20261221-093000_wouters.csv') -ItemType File
        $null = New-TestRequestFile -Folder $share.Inbox -Name 'wouters.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6'

        $result = Receive-ScoutRequest

        Split-Path -Path $result.Destination -Leaf | Should -Be '20261221-093000_2_wouters.csv'
        Get-ChildItem -Path $share.Archive | Should -HaveCount 2
    }

    It 'stopt met een fout als de inbox niet bereikbaar is' {
        Remove-Item -Path $share.Inbox -Recurse

        { Receive-ScoutRequest } | Should -Throw -ErrorId 'FolderNotFound,Receive-ScoutRequest'
    }

    It 'verwerkt de voorbeeldaanvragen uit examples/aanvragen' {
        $null = New-ScoutItem -Name 'Seinvlag' -WeightKg 0.3
        $null = New-ScoutItem -Name 'Bijl' -WeightKg 1.8
        $null = New-ScoutItem -Name 'Kookpot 20L' -WeightKg 4
        $null = New-ScoutActivity -Name 'Zomerkamp 2027' -StartDate '2027-07-21' -EndDate '2027-07-31' -Branch 'Wouters', 'Jonggivers'
        Copy-Item -Path "$PSScriptRoot/../examples/aanvragen/*.csv" -Destination $share.Inbox

        $results = Receive-ScoutRequest -WarningAction SilentlyContinue

        @($results | Where-Object Status -eq 'Processed').Branch | Sort-Object | Should -Be 'Jonggivers', 'Kapoenen', 'Wouters'
        @($results | Where-Object Status -eq 'Rejected').FileName | Should -Be 'kapoenen-met-fouten.csv'
        Get-ChildItem -Path $share.Inbox | Should -HaveCount 0
    }
}

Describe 'Receive-ScoutRequest: configuratie' {

    It 'stopt met een fout als de quarantainemap niet ingesteld is' {
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().Guid)
        $null = New-Item -Path $root -ItemType Directory
        $configPath = Join-Path -Path $root -ChildPath 'config.json'
        @{
            Paths = @{ Data = './data'; Inbox = './inbox'; Archive = './verwerkt' }
            Truck = @{ MaxLoadKg = 1000 }
        } | ConvertTo-Json -Depth 3 | Set-Content -Path $configPath -Encoding UTF8
        Import-ScoutConfiguration -Path $configPath
        Initialize-ScoutDataStore

        { Receive-ScoutRequest } | Should -Throw -ErrorId 'FolderNotConfigured,Receive-ScoutRequest'
    }
}
