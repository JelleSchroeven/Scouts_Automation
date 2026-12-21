#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
<#
    Pester-tests voor het onderdeel Gegevensbeheer (MVP 1): configuratie, opslag,
    takken, materiaalartikelen, voorraad en activiteiten.

    Uitvoeren vanuit de root van de repository:
        Invoke-Pester -Path .\tests -Output Detailed

    Elke test werkt in een eigen, lege datamap in TestDrive (een tijdelijke map die
    Pester na de test opruimt). De echte gegevens in data/ worden nooit aangeraakt.
#>
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '',
    Justification = 'Pester: variabelen uit BeforeEach en BeforeDiscovery worden in It-blokken gebruikt.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
    Justification = 'Testhulpfunctie die enkel in TestDrive werkt.')]
param()

BeforeAll {
    $modulePath = "$PSScriptRoot/../src/ScoutAutomation/ScoutAutomation.psd1"
    Import-Module -Name $modulePath -Force

    # Maakt een nieuwe configuratie met een lege datamap en laadt die.
    # Geeft het pad naar de datamap terug.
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

# Publieke functies geven fouten door met $PSCmdlet.ThrowTerminatingError(). PowerShell plakt
# daarbij de naam van de functie achter de ErrorId: 'ConfigurationNotFound,Import-ScoutConfiguration'.
# -ErrorId vergelijkt exact, dus de tests verwachten die volledige FullyQualifiedErrorId.
Describe 'Import-ScoutConfiguration' {

    It 'zet relatieve paden om naar volledige paden' {
        $dataPath = New-TestDataStore

        $config = Get-ScoutConfiguration
        [System.IO.Path]::IsPathRooted($config.Paths.Data) | Should -BeTrue
        $config.Paths.Data | Should -Be ([System.IO.Path]::GetFullPath($dataPath))
        $config.Storage.LockTimeoutSeconds | Should -Be 1
    }

    It 'weigert een bestand dat niet bestaat' {
        { Import-ScoutConfiguration -Path (Join-Path $TestDrive 'bestaat-niet.json') } |
            Should -Throw -ErrorId 'ConfigurationNotFound,Import-ScoutConfiguration'
    }

    It 'weigert een configuratie zonder datamap' {
        $path = Join-Path $TestDrive 'zonder-data.json'
        '{ "Truck": { "MaxLoadKg": 1000 } }' | Set-Content -Path $path

        { Import-ScoutConfiguration -Path $path } | Should -Throw -ErrorId 'ConfigurationInvalid,Import-ScoutConfiguration'
    }

    It 'weigert een ongeldige laadcapaciteit' {
        $path = Join-Path $TestDrive 'capaciteit.json'
        '{ "Paths": { "Data": "./data" }, "Truck": { "MaxLoadKg": 0 } }' | Set-Content -Path $path

        { Import-ScoutConfiguration -Path $path } | Should -Throw -ExpectedMessage '*MaxLoadKg*'
    }

    It 'weigert een bestand met ongeldige JSON' {
        $path = Join-Path $TestDrive 'kapot.json'
        '{ dit is geen json' | Set-Content -Path $path

        { Import-ScoutConfiguration -Path $path } | Should -Throw -ErrorId 'ConfigurationInvalid,Import-ScoutConfiguration'
    }
}

Describe 'Initialize-ScoutDataStore' {

    It 'maakt de datamap en vier lege gegevensbestanden aan' {
        $dataPath = New-TestDataStore

        foreach ($file in 'branches.json', 'catalog.json', 'stock.json', 'activities.json') {
            $filePath = Join-Path $dataPath $file
            $filePath | Should -Exist
            (Get-Content -Path $filePath -Raw).Trim() | Should -Be '[]'
        }
    }

    It 'maakt niets aan met -WhatIf' {
        $dataPath = New-TestDataStore -SkipInitialize

        Initialize-ScoutDataStore -WhatIf

        $dataPath | Should -Not -Exist
    }

    It 'overschrijft bestaande gegevens niet' {
        $null = New-TestDataStore
        $null = New-ScoutBranch -Name 'Wouters'

        Initialize-ScoutDataStore

        Get-ScoutBranch | Should -HaveCount 1
    }

    It 'geeft een duidelijke fout als de opslag nog niet aangemaakt is' {
        $null = New-TestDataStore -SkipInitialize

        { Get-ScoutItem } | Should -Throw -ErrorId 'DataFileNotFound,Get-ScoutItem'
    }
}

Describe 'Takken' {

    BeforeEach {
        $null = New-TestDataStore
    }

    It 'registreert takken via de pipeline' {
        'Kapoenen', 'Wouters', 'Jonggivers' | New-ScoutBranch | Should -HaveCount 3

        Get-ScoutBranch | Should -HaveCount 3
        (Get-ScoutBranch -Name 'Wouters').PSObject.TypeNames | Should -Contain 'ScoutAutomation.Branch'
    }

    It 'weigert een dubbele tak, ook met andere hoofdletters' {
        $null = New-ScoutBranch -Name 'Wouters'

        $null = New-ScoutBranch -Name 'WOUTERS' -ErrorAction SilentlyContinue -ErrorVariable err

        $err | Should -HaveCount 1
        $err[0].FullyQualifiedErrorId | Should -BeLike 'BranchAlreadyExists*'
        Get-ScoutBranch | Should -HaveCount 1
    }

    It 'past de omschrijving aan met Set-ScoutBranch' {
        $null = New-ScoutBranch -Name 'Wouters'

        Set-ScoutBranch -Name 'wouters' -Description '8 tot 11 jaar'

        (Get-ScoutBranch -Name 'Wouters').Description | Should -Be '8 tot 11 jaar'
    }

    It 'verwijdert geen tak die nog aan een activiteit gekoppeld is' {
        $null = New-ScoutBranch -Name 'Wouters'
        $null = New-ScoutActivity -Name 'Weekend' -StartDate '2027-03-05' -EndDate '2027-03-07' -Branch 'Wouters'

        Remove-ScoutBranch -Name 'Wouters' -ErrorAction SilentlyContinue -ErrorVariable err

        $err[0].FullyQualifiedErrorId | Should -BeLike 'BranchInUse*'
        Get-ScoutBranch | Should -HaveCount 1
    }

    It 'geeft een fout voor een onbekende naam, maar niet voor een leeg zoekpatroon' {
        Get-ScoutBranch -Name 'Bestaat niet' -ErrorAction SilentlyContinue -ErrorVariable err
        $err | Should -HaveCount 1

        Get-ScoutBranch -Name 'Z*' -ErrorVariable err2
        $err2 | Should -HaveCount 0
    }
}

Describe 'Materiaalartikelen' {

    BeforeEach {
        $dataPath = New-TestDataStore
        $catalogPath = Join-Path $dataPath 'catalog.json'
    }

    It 'leest een catalogus in uit een CSV met Nederlandse kolomnamen' {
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

    It 'slaat één artikel op als JSON-array (ook in Windows PowerShell 5.1)' {
        $null = New-ScoutItem -Name 'Schild' -WeightKg 1.2

        (Get-Content -Path $catalogPath -Raw).TrimStart() | Should -BeLike '`[*'
    }

    It 'weigert een negatief gewicht' {
        { New-ScoutItem -Name 'Schild' -WeightKg -1 } | Should -Throw
    }

    It 'slaat de andere artikelen op als er één dubbel is' {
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

    It 'wijzigt enkel de opgegeven eigenschappen' {
        $null = New-ScoutItem -Name 'Tent 6p' -Category 'Kampeermateriaal' -WeightKg 18.5

        Set-ScoutItem -Name 'Tent 6p' -WeightKg 21

        $tent = Get-ScoutItem -Name 'Tent 6p'
        $tent.WeightKg | Should -Be 21
        $tent.Category | Should -Be 'Kampeermateriaal'
    }

    It 'wijzigt niets met -WhatIf' {
        $null = New-ScoutItem -Name 'Tent 6p' -WeightKg 18.5
        $before = (Get-FileHash -Path $catalogPath).Hash

        Set-ScoutItem -Name 'Tent 6p' -WeightKg 99 -WhatIf
        Remove-ScoutItem -Name 'Tent 6p' -WhatIf

        (Get-FileHash -Path $catalogPath).Hash | Should -Be $before
    }

    It 'filtert met wildcards en op categorie' {
        $null = @(
            [pscustomobject]@{ Name = 'Tent 6p'; Category = 'Kampeermateriaal'; WeightKg = 18.5 }
            [pscustomobject]@{ Name = 'Tent 4p'; Category = 'Kampeermateriaal'; WeightKg = 12 }
            [pscustomobject]@{ Name = 'Kookpot'; Category = 'Keuken'; WeightKg = 4 }
        ) | New-ScoutItem

        Get-ScoutItem -Name 'tent*' | Should -HaveCount 2
        Get-ScoutItem -Category 'Keuken' | Should -HaveCount 1
    }

    It 'verwijdert geen artikel met voorraad zonder -Force' {
        $null = New-ScoutItem -Name 'Schild' -WeightKg 1.2
        Set-ScoutStock -ItemName 'Schild' -Quantity 6

        Remove-ScoutItem -Name 'Schild' -ErrorAction SilentlyContinue -ErrorVariable err

        $err[0].FullyQualifiedErrorId | Should -BeLike 'ItemHasStock*'
        Get-ScoutItem | Should -HaveCount 1
    }

    It 'verwijdert artikel en voorraad samen met -Force' {
        $null = New-ScoutItem -Name 'Schild' -WeightKg 1.2
        Set-ScoutStock -ItemName 'Schild' -Quantity 6

        Remove-ScoutItem -Name 'Schild' -Force

        Get-ScoutItem | Should -HaveCount 0
        Get-ScoutStock | Should -HaveCount 0
    }
}

Describe 'Voorraad' {

    BeforeEach {
        $dataPath = New-TestDataStore
        $stockPath = Join-Path $dataPath 'stock.json'
        $null = New-ScoutItem -Name 'Schild' -WeightKg 1.2
        $null = New-ScoutItem -Name 'Tent 6p' -WeightKg 18.5
    }

    It 'weigert voorraad voor een onbekend artikel' {
        Set-ScoutStock -ItemName 'Kano' -Quantity 2 -ErrorAction SilentlyContinue -ErrorVariable err

        $err[0].FullyQualifiedErrorId | Should -BeLike 'ItemNotFound*'
        Get-ScoutStock | Should -HaveCount 0
    }

    It 'stelt de voorraad in en past ze daarna aan' {
        Set-ScoutStock -ItemName 'Schild' -Quantity 6
        $result = Set-ScoutStock -ItemName 'Schild' -Adjustment -2 -PassThru

        $result.Quantity | Should -Be 4
        (Get-ScoutStock -ItemName 'Schild').Quantity | Should -Be 4
    }

    It 'neemt de schrijfwijze uit de catalogus over' {
        Set-ScoutStock -ItemName 'schild' -Quantity 1

        (Get-ScoutStock).ItemName | Should -BeExactly 'Schild'
    }

    It 'laat de voorraad nooit negatief worden' {
        Set-ScoutStock -ItemName 'Schild' -Quantity 2
        $before = (Get-FileHash -Path $stockPath).Hash

        Set-ScoutStock -ItemName 'Schild' -Adjustment -3 -ErrorAction SilentlyContinue -ErrorVariable err

        $err[0].FullyQualifiedErrorId | Should -BeLike 'StockNegative*'
        (Get-FileHash -Path $stockPath).Hash | Should -Be $before
    }

    It 'toont artikelen zonder voorraadregel met -IncludeMissing' {
        Set-ScoutStock -ItemName 'Schild' -Quantity 6

        Get-ScoutStock | Should -HaveCount 1
        $all = Get-ScoutStock -IncludeMissing
        $all | Should -HaveCount 2
        ($all | Where-Object ItemName -eq 'Tent 6p').Quantity | Should -Be 0
    }

    It 'verwerkt een inventarislijst via de pipeline in één schrijfactie' {
        @(
            [pscustomobject]@{ Artikel = 'Schild'; Aantal = 8 }
            [pscustomobject]@{ Artikel = 'Tent 6p'; Aantal = 3 }
        ) | Set-ScoutStock

        (Get-ScoutStock -ItemName 'Tent 6p').Quantity | Should -Be 3
        (Get-ScoutStock -ItemName 'Schild').LastUpdated | Should -BeOfType [datetime]
    }
}

Describe 'Activiteiten' {

    BeforeEach {
        $null = New-TestDataStore
        $null = 'Wouters', 'Jonggivers', 'Givers' | New-ScoutBranch
    }

    It 'registreert een activiteit en bewaart de datums correct' {
        $null = New-ScoutActivity -Name 'Zomerkamp 2027' -StartDate '2027-07-21' -EndDate '2027-07-31' -Branch 'wouters', 'Jonggivers'

        $camp = Get-ScoutActivity -Name 'Zomerkamp 2027'
        $camp.StartDate | Should -Be ([datetime]'2027-07-21')
        $camp.EndDate | Should -BeOfType [datetime]
        $camp.Branches | Should -Be @('Wouters', 'Jonggivers')
    }

    It 'weigert een einddatum voor de startdatum' {
        New-ScoutActivity -Name 'Fout' -StartDate '2027-07-31' -EndDate '2027-07-21' -Branch 'Wouters' -ErrorAction SilentlyContinue -ErrorVariable err

        $err[0].FullyQualifiedErrorId | Should -BeLike 'ActivityInvalidPeriod*'
        Get-ScoutActivity | Should -HaveCount 0
    }

    It 'weigert een onbekende tak' {
        New-ScoutActivity -Name 'Weekend' -StartDate '2027-03-05' -EndDate '2027-03-07' -Branch 'Pioniers' -ErrorAction SilentlyContinue -ErrorVariable err

        $err[0].FullyQualifiedErrorId | Should -BeLike 'BranchNotFound*'
    }

    It 'vervangt de takken met Set-ScoutActivity' {
        $null = New-ScoutActivity -Name 'Weekend' -StartDate '2027-03-05' -EndDate '2027-03-07' -Branch 'Wouters'

        Set-ScoutActivity -Name 'Weekend' -Branch 'Givers', 'Jonggivers'

        (Get-ScoutActivity -Name 'Weekend').Branches | Should -Be @('Givers', 'Jonggivers')
    }

    It 'filtert op tak en op komende activiteiten' {
        $null = New-ScoutActivity -Name 'Oud weekend' -StartDate '2020-03-05' -EndDate '2020-03-07' -Branch 'Wouters'
        $null = New-ScoutActivity -Name 'Zomerkamp 2099' -StartDate '2099-07-21' -EndDate '2099-07-31' -Branch 'Givers'

        Get-ScoutActivity -Branch 'Wouters' | Should -HaveCount 1
        (Get-ScoutActivity -Upcoming).Name | Should -Be 'Zomerkamp 2099'
    }
}

Describe 'Opslag: lock, versiecontrole en foutieve bestanden' {

    BeforeEach {
        $dataPath = New-TestDataStore
    }

    It 'schrijft niet als het bestand intussen door iemand anders gewijzigd werd' {
        InModuleScope ScoutAutomation {
            $snapshot = Read-ScoutData -Entity Branch

            # Iemand anders voegt intussen een tak toe.
            $null = New-ScoutBranch -Name 'Wouters'

            $snapshot.Items.Add([pscustomobject]@{ Name = 'Givers'; Description = '' })
            { Save-ScoutData -Entity Branch -Items $snapshot.Items -ExpectedVersion $snapshot.Version } |
                Should -Throw -ErrorId 'DataFileChanged'
        }

        (Get-ScoutBranch).Name | Should -Be 'Wouters'
    }

    It 'wacht op een lock en geeft op na de timeout' {
        $lockPath = Join-Path $dataPath 'branches.json.lock'
        $lock = [System.IO.FileStream]::new($lockPath, 'OpenOrCreate', 'ReadWrite', 'None')
        try {
            { New-ScoutBranch -Name 'Wouters' } | Should -Throw -ErrorId 'DataFileLocked,New-ScoutBranch'
        }
        finally {
            $lock.Dispose()
        }

        # Na het vrijgeven van de lock lukt het wel.
        New-ScoutBranch -Name 'Wouters' | Should -HaveCount 1
    }

    It 'geeft een duidelijke fout bij een kapot gegevensbestand' {
        'dit is geen json' | Set-Content -Path (Join-Path $dataPath 'catalog.json')

        { Get-ScoutItem } | Should -Throw -ErrorId 'DataFileInvalid,Get-ScoutItem'
    }

    It 'laat geen tijdelijke of lockbestanden achter' {
        $null = New-ScoutBranch -Name 'Wouters'

        Get-ChildItem -Path $dataPath -Filter '*.tmp' | Should -HaveCount 0
        Get-ChildItem -Path $dataPath -Filter '*.lock' | Should -HaveCount 0
    }
}

Describe 'Module volgt de PowerShell-richtlijnen' {

    BeforeDiscovery {
        $commands = Get-Command -Module ScoutAutomation -CommandType Function -ErrorAction SilentlyContinue
        if (-not $commands) {
            Import-Module -Name "$PSScriptRoot/../src/ScoutAutomation/ScoutAutomation.psd1" -Force
            $commands = Get-Command -Module ScoutAutomation -CommandType Function
        }
        $commandCases = foreach ($command in $commands) { @{ Command = $command } }
    }

    It '<Command> gebruikt een goedgekeurd werkwoord' -ForEach $commandCases {
        (Get-Verb).Verb | Should -Contain $Command.Verb
    }

    It '<Command> heeft comment-based help met een voorbeeld' -ForEach $commandCases {
        $help = Get-Help -Name $Command.Name -Full
        $help.Synopsis | Should -Not -BeNullOrEmpty
        $help.Examples | Should -Not -BeNullOrEmpty
    }

    It '<Command> ondersteunt -WhatIf als het iets wijzigt' -ForEach $commandCases {
        if ($Command.Verb -in 'New', 'Set', 'Remove', 'Initialize', 'Receive') {
            $Command.Parameters.Keys | Should -Contain 'WhatIf'
        }
    }
}
