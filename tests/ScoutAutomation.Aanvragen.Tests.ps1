#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
<#
    Pester-tests voor het inlezen van de materiaalaanvragen per tak (Import-ScoutRequest).

    Uitvoeren vanuit de root van de repository:
        Invoke-Pester -Path .\tests -Output Detailed

    Elke test werkt in een eigen map in TestDrive met een eigen datamap en inbox.
    De echte gegevens in data/ en inbox/ worden nooit aangeraakt.
#>
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '',
    Justification = 'Pester: variabelen uit BeforeEach worden in It-blokken gebruikt.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
    Justification = 'Testhulpfuncties die enkel in TestDrive werken.')]
param()

BeforeAll {
    $modulePath = "$PSScriptRoot/../src/ScoutAutomation/ScoutAutomation.psd1"
    Import-Module -Name $modulePath -Force

    # Maakt een configuratie met datamap en inbox, en vult de gegevens:
    # takken Wouters, Jonggivers en Kapoenen, een kleine catalogus en een kamp
    # waaraan enkel Wouters en Jonggivers deelnemen. Geeft het pad naar de inbox terug.
    function New-TestInbox {
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().Guid)
        $null = New-Item -Path $root -ItemType Directory
        $configPath = Join-Path -Path $root -ChildPath 'config.json'

        @{
            Paths   = @{ Data = './data'; Inbox = './inbox' }
            Truck   = @{ MaxLoadKg = 1000; WarningThresholdPercent = 90 }
            Storage = @{ LockTimeoutSeconds = 1 }
        } | ConvertTo-Json -Depth 3 | Set-Content -Path $configPath -Encoding UTF8

        Import-ScoutConfiguration -Path $configPath
        Initialize-ScoutDataStore
        'Wouters', 'Jonggivers', 'Kapoenen' | ForEach-Object { $null = New-ScoutBranch -Name $_ }
        $null = New-ScoutItem -Name 'Schild' -WeightKg 1.2
        $null = New-ScoutItem -Name 'Tent 6p' -WeightKg 18.5
        $null = New-ScoutItem -Name 'Pollepel' -WeightKg 0.1
        $null = New-ScoutActivity -Name 'Zomerkamp 2027' -StartDate '2027-07-21' -EndDate '2027-07-31' -Branch 'Wouters', 'Jonggivers'

        $inbox = Join-Path -Path $root -ChildPath 'inbox'
        $null = New-Item -Path $inbox -ItemType Directory
        $inbox
    }

    # Schrijft een aanvraagbestand. Standaard UTF-8 zonder BOM, zoals veel editors.
    function New-TestRequestFile {
        param(
            [string] $Folder,
            [string] $Name,
            [string[]] $Line,
            [ValidateSet('Utf8', 'Utf8Bom', 'Windows1252')]
            [string] $Encoding = 'Utf8'
        )
        $path = Join-Path -Path $Folder -ChildPath $Name
        $text = ($Line -join "`r`n") + "`r`n"
        switch ($Encoding) {
            'Utf8' { $enc = [System.Text.UTF8Encoding]::new($false) }
            'Utf8Bom' { $enc = [System.Text.UTF8Encoding]::new($true) }
            'Windows1252' { $enc = [System.Text.Encoding]::GetEncoding(1252) }
        }
        [System.IO.File]::WriteAllText($path, $text, $enc)
        $path
    }
}

AfterAll {
    Remove-Module -Name ScoutAutomation -Force -ErrorAction SilentlyContinue
}

Describe 'Import-ScoutRequest: geldige aanvragen' {

    BeforeEach {
        $inbox = New-TestInbox
    }

    It 'leest een Excel-CSV met puntkomma in' {
        $null = New-TestRequestFile -Folder $inbox -Name 'wouters.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6', 'Wouters;Tent 6p;4'

        $request = Import-ScoutRequest

        $request | Should -HaveCount 1
        $request.PSObject.TypeNames | Should -Contain 'ScoutAutomation.Request'
        $request.Branch | Should -Be 'Wouters'
        $request.FileName | Should -Be 'wouters.csv'
        $request.ItemCount | Should -Be 2
        ($request.Lines | Where-Object ItemName -eq 'Schild').Quantity | Should -Be 6
        ($request.Lines | Where-Object ItemName -eq 'Tent 6p').Quantity | Should -Be 4
    }

    It 'leest een CSV met komma in' {
        $null = New-TestRequestFile -Folder $inbox -Name 'jonggivers.csv' -Line 'Tak,Artikel,Aantal', 'Jonggivers,Schild,4'

        (Import-ScoutRequest).Lines[0].Quantity | Should -Be 4
    }

    It 'geeft één aanvraag per bestand in de inbox' {
        $null = New-TestRequestFile -Folder $inbox -Name 'wouters.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6'
        $null = New-TestRequestFile -Folder $inbox -Name 'jonggivers.csv' -Line 'Tak;Artikel;Aantal', 'Jonggivers;Schild;4'

        $requests = Import-ScoutRequest

        $requests | Should -HaveCount 2
        $requests.Branch | Should -Be 'Jonggivers', 'Wouters'
    }

    It 'neemt de schrijfwijze uit de takkenlijst en catalogus over' {
        $null = New-TestRequestFile -Folder $inbox -Name 'w.csv' -Line 'tak;artikel;aantal', ' wouters ;SCHILD; 6 '

        $request = Import-ScoutRequest

        $request.Branch | Should -Be 'Wouters'
        $request.Lines[0].ItemName | Should -Be 'Schild'
        $request.Lines[0].Quantity | Should -Be 6
    }

    It 'aanvaardt Engelse kolomnamen' {
        $null = New-TestRequestFile -Folder $inbox -Name 'w.csv' -Line 'Branch;Item;Quantity', 'Wouters;Schild;6'

        (Import-ScoutRequest).Branch | Should -Be 'Wouters'
    }

    It 'haalt de tak uit de bestandsnaam <FileName> als de kolom Tak ontbreekt' -ForEach @(
        @{ FileName = 'Wouters.csv'; Expected = 'Wouters' }
        @{ FileName = 'jonggivers_zomerkamp.csv'; Expected = 'Jonggivers' }
        @{ FileName = 'KAPOENEN - weekend.csv'; Expected = 'Kapoenen' }
    ) {
        $null = New-TestRequestFile -Folder $inbox -Name $FileName -Line 'Artikel;Aantal', 'Schild;6'

        $request = Import-ScoutRequest

        $request.Branch | Should -Be $Expected
        $request.BranchSource | Should -Be 'FileName'
        $request.Lines[0].Branch | Should -Be $Expected
    }

    It 'gebruikt de kolom Tak als die er is' {
        $null = New-TestRequestFile -Folder $inbox -Name 'Jonggivers.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6'

        $request = Import-ScoutRequest

        $request.Branch | Should -Be 'Wouters'
        $request.BranchSource | Should -Be 'Column'
    }

    It 'koppelt de aanvraag aan een activiteit als de kolom Activiteit ingevuld is' {
        $null = New-TestRequestFile -Folder $inbox -Name 'w.csv' -Line 'Tak;Artikel;Aantal;Activiteit', 'Wouters;Schild;6;zomerkamp 2027'

        (Import-ScoutRequest).Activity | Should -Be 'Zomerkamp 2027'
    }

    It 'slaat lege regels over en bewaart het juiste regelnummer' {
        $null = New-TestRequestFile -Folder $inbox -Name 'w.csv' -Line 'Tak;Artikel;Aantal', '', 'Wouters;Schild;6', ';;', 'Wouters;Tent 6p;2'

        $request = Import-ScoutRequest

        $request.ItemCount | Should -Be 2
        $request.Lines[0].LineNumber | Should -Be 3
        $request.Lines[1].LineNumber | Should -Be 5
    }

    It 'leest letters met accenten correct in, met en zonder BOM en in Windows-1252' -ForEach @(
        @{ Encoding = 'Utf8' }
        @{ Encoding = 'Utf8Bom' }
        @{ Encoding = 'Windows1252' }
    ) {
        $null = New-ScoutItem -Name 'Crêpepan' -WeightKg 1.5
        $null = New-TestRequestFile -Folder $inbox -Name 'w.csv' -Encoding $Encoding -Line 'Tak;Artikel;Aantal', 'Wouters;Crêpepan;2'

        (Import-ScoutRequest).Lines[0].ItemName | Should -Be 'Crêpepan'
    }

    It 'leest één bestand in via -Path en via de pipeline' {
        $path = New-TestRequestFile -Folder $inbox -Name 'w.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6'

        (Import-ScoutRequest -Path $path).Branch | Should -Be 'Wouters'
        (Get-ChildItem -Path $inbox -Filter '*.csv' | Import-ScoutRequest).Branch | Should -Be 'Wouters'
    }

    It 'negeert bestanden die geen CSV zijn' {
        Set-Content -Path (Join-Path $inbox 'leesmij.txt') -Value 'geen aanvraag'

        Import-ScoutRequest | Should -BeNullOrEmpty
    }

    It 'geeft niets terug en geen fout bij een lege inbox' {
        { Import-ScoutRequest -ErrorAction Stop } | Should -Not -Throw
        Import-ScoutRequest | Should -BeNullOrEmpty
    }

    It 'verplaatst of wijzigt geen bestanden' {
        $path = New-TestRequestFile -Folder $inbox -Name 'w.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6'
        $before = (Get-FileHash -Path $path).Hash

        $null = Import-ScoutRequest

        $path | Should -Exist
        (Get-FileHash -Path $path).Hash | Should -Be $before
    }
}

Describe 'Import-ScoutRequest: ongeldige aanvragen' {

    BeforeEach {
        $inbox = New-TestInbox
    }

    # Leest de inbox in en geeft de eerste fout terug (de functie zelf gaat verder).
    BeforeAll {
        function Get-ImportError {
            param([string] $Path)
            $errors = $null
            $null = Import-ScoutRequest -Path $Path -ErrorVariable errors -ErrorAction SilentlyContinue
            $errors | Select-Object -First 1
        }
    }

    It 'weigert een onbekende tak' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal', 'Pioniers;Schild;6'

        $err = Get-ImportError -Path $path

        $err.FullyQualifiedErrorId | Should -BeLike 'RequestInvalid*'
        $err.Exception.Message | Should -BeLike "*tak 'Pioniers' bestaat niet*"
        $err.TargetObject | Should -Be $path
    }

    It 'weigert een artikel dat niet in de catalogus staat, met regelnummer' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6', 'Wouters;Springkasteel;1'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike "*Regel 3*'Springkasteel' staat niet in de catalogus*"
    }

    It 'weigert een aantal dat <Description> is' -ForEach @(
        @{ Value = 'veel'; Description = 'geen getal' }
        @{ Value = '2.5'; Description = 'geen geheel getal' }
        @{ Value = '0'; Description = 'nul' }
        @{ Value = '-3'; Description = 'negatief' }
        @{ Value = ''; Description = 'leeg' }
    ) {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal', "Wouters;Schild;$Value"

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike '*Regel 2*aantal*'
    }

    It 'weigert een bestand met meerdere takken' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6', 'Jonggivers;Schild;4'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike '*maar over één tak*'
    }

    It 'weigert een artikel dat twee keer in hetzelfde bestand staat' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6', 'Wouters;schild;2'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike "*Regel 3*staat al op regel 2*"
    }

    It 'weigert een bestand zonder kolom Tak als de bestandsnaam <FileName> geen tak is' -ForEach @(
        @{ FileName = 'aanvraag.csv' }
        @{ FileName = 'Woutersen.csv' }
    ) {
        $path = New-TestRequestFile -Folder $inbox -Name $FileName -Line 'Artikel;Aantal', 'Schild;6'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike "*geen kolom Tak*'$FileName' begint niet met een bekende tak*"
    }

    It 'weigert een bestand zonder verplichte kolom' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel', 'Wouters;Schild'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike "*kolom 'Aantal' ontbreekt*"
    }

    It 'weigert een bestand met enkel een kopregel' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike '*geen aanvraagregels*'
    }

    It 'weigert een leeg bestand' {
        $path = Join-Path $inbox 'leeg.csv'
        [System.IO.File]::WriteAllText($path, '')

        (Get-ImportError -Path $path).FullyQualifiedErrorId | Should -BeLike 'RequestInvalid*'
    }

    It 'weigert een kopregel met een dubbele kolom' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal;Aantal', 'Wouters;Schild;6;7'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike "*kolom 'Aantal' staat meer dan één keer*"
    }

    It 'weigert een activiteit die niet bestaat' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal;Activiteit', 'Wouters;Schild;6;Winterkamp'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike "*activiteit 'Winterkamp' bestaat niet*"
    }

    It 'weigert een tak die niet aan de activiteit deelneemt' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal;Activiteit', 'Kapoenen;Schild;3;Zomerkamp 2027'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike "*'Kapoenen' neemt niet deel aan 'Zomerkamp 2027'*"
    }

    It 'meldt alle problemen van een bestand in één keer' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Springkasteel;1', 'Wouters;Schild;veel'

        $message = (Get-ImportError -Path $path).Exception.Message

        $message | Should -BeLike '*Regel 2*'
        $message | Should -BeLike '*Regel 3*'
    }

    It 'verwerkt de geldige bestanden verder als één bestand ongeldig is' {
        $null = New-TestRequestFile -Folder $inbox -Name 'a-fout.csv' -Line 'Tak;Artikel;Aantal', 'Pioniers;Schild;6'
        $null = New-TestRequestFile -Folder $inbox -Name 'b-wouters.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6'

        $errors = $null
        $requests = Import-ScoutRequest -ErrorVariable errors -ErrorAction SilentlyContinue

        $requests | Should -HaveCount 1
        $requests.Branch | Should -Be 'Wouters'
        $errors | Should -HaveCount 1
        $errors[0].TargetObject | Should -BeLike '*a-fout.csv'
    }

    It 'geeft een fout als het pad niet bestaat' {
        $err = Get-ImportError -Path (Join-Path $inbox 'bestaat-niet.csv')

        $err.FullyQualifiedErrorId | Should -BeLike 'RequestPathNotFound*'
    }
}

Describe 'Import-ScoutRequest: configuratie' {

    It 'geeft een blokkerende fout als er geen inbox ingesteld is en geen -Path opgegeven is' {
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().Guid)
        $null = New-Item -Path $root -ItemType Directory
        $configPath = Join-Path -Path $root -ChildPath 'config.json'
        @{
            Paths = @{ Data = './data' }
            Truck = @{ MaxLoadKg = 1000 }
        } | ConvertTo-Json -Depth 3 | Set-Content -Path $configPath -Encoding UTF8
        Import-ScoutConfiguration -Path $configPath
        Initialize-ScoutDataStore

        { Import-ScoutRequest } | Should -Throw -ErrorId 'InboxNotConfigured,Import-ScoutRequest'
    }
}

Describe 'Import-ScoutRequest: tijdstip van indienen' {

    It 'neemt in SubmittedAt over wanneer het bestand laatst bewaard werd' {
        $inbox = New-TestInbox
        $path = New-TestRequestFile -Folder $inbox -Name 'wouters.csv' -Line 'Artikel;Aantal', 'Schild;6'
        $savedAt = [datetime]'2026-12-20 09:15'
        [System.IO.File]::SetLastWriteTime($path, $savedAt)

        (Import-ScoutRequest -Path $path).SubmittedAt | Should -Be $savedAt
    }
}

Describe 'Voorbeeldaanvragen in examples/aanvragen' {

    It 'leest de geldige voorbeelden in en weigert het foutieve voorbeeld' {
        $null = New-TestInbox
        $null = New-ScoutItem -Name 'Seinvlag' -WeightKg 0.3
        $null = New-ScoutItem -Name 'Bijl' -WeightKg 1.8
        $null = New-ScoutItem -Name 'Kookpot 20L' -WeightKg 4

        $errors = $null
        $requests = Import-ScoutRequest -Path "$PSScriptRoot/../examples/aanvragen" -ErrorVariable errors -ErrorAction SilentlyContinue

        $requests.Branch | Should -Be 'Jonggivers', 'Kapoenen', 'Wouters'
        ($requests | Where-Object Branch -eq 'Kapoenen').BranchSource | Should -Be 'FileName'
        $errors | Should -HaveCount 1
        $errors[0].Exception.Message | Should -BeLike '*kapoenen-met-fouten.csv*'
    }
}
