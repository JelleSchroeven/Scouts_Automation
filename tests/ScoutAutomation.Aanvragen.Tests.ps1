#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
<#
    Pester tests for reading the material requests of each branch (Import-ScoutRequest).

    Run from the repository root:
        Invoke-Pester -Path .\tests -Output Detailed

    Every test works in its own folder in TestDrive with its own data folder and inbox.
    The real data in data/ and inbox/ is never touched.
#>
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '',
    Justification = 'Pester: variables from BeforeEach are used in It blocks.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
    Justification = 'Test helpers that only work in TestDrive.')]
param()

BeforeAll {
    $modulePath = "$PSScriptRoot/../src/ScoutAutomation/ScoutAutomation.psd1"
    Import-Module -Name $modulePath -Force

    # Creates a configuration with a data folder and inbox, and fills the data: branches
    # Wouters, Jonggivers and Kapoenen, a small catalogue and a camp in which only Wouters
    # and Jonggivers take part. Returns the path to the inbox.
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

    # Writes a request file. UTF-8 without BOM by default, like many editors.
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

Describe 'Import-ScoutRequest: valid requests' {

    BeforeEach {
        $inbox = New-TestInbox
    }

    It 'reads an Excel CSV with semicolons' {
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

    It 'reads a CSV with commas' {
        $null = New-TestRequestFile -Folder $inbox -Name 'jonggivers.csv' -Line 'Tak,Artikel,Aantal', 'Jonggivers,Schild,4'

        (Import-ScoutRequest).Lines[0].Quantity | Should -Be 4
    }

    It 'returns one request per file in the inbox' {
        $null = New-TestRequestFile -Folder $inbox -Name 'wouters.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6'
        $null = New-TestRequestFile -Folder $inbox -Name 'jonggivers.csv' -Line 'Tak;Artikel;Aantal', 'Jonggivers;Schild;4'

        $requests = Import-ScoutRequest

        $requests | Should -HaveCount 2
        $requests.Branch | Should -Be 'Jonggivers', 'Wouters'
    }

    It 'uses the spelling from the branch list and the catalogue' {
        $null = New-TestRequestFile -Folder $inbox -Name 'w.csv' -Line 'tak;artikel;aantal', ' wouters ;SCHILD; 6 '

        $request = Import-ScoutRequest

        $request.Branch | Should -Be 'Wouters'
        $request.Lines[0].ItemName | Should -Be 'Schild'
        $request.Lines[0].Quantity | Should -Be 6
    }

    It 'accepts English column names' {
        $null = New-TestRequestFile -Folder $inbox -Name 'w.csv' -Line 'Branch;Item;Quantity', 'Wouters;Schild;6'

        (Import-ScoutRequest).Branch | Should -Be 'Wouters'
    }

    It 'takes the branch from the file name <FileName> if the column Tak is missing' -ForEach @(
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

    It 'uses the column Tak if it is there' {
        $null = New-TestRequestFile -Folder $inbox -Name 'Jonggivers.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6'

        $request = Import-ScoutRequest

        $request.Branch | Should -Be 'Wouters'
        $request.BranchSource | Should -Be 'Column'
    }

    It 'links the request to an activity if the column Activiteit is filled in' {
        $null = New-TestRequestFile -Folder $inbox -Name 'w.csv' -Line 'Tak;Artikel;Aantal;Activiteit', 'Wouters;Schild;6;zomerkamp 2027'

        (Import-ScoutRequest).Activity | Should -Be 'Zomerkamp 2027'
    }

    It 'skips empty lines and keeps the right line number' {
        $null = New-TestRequestFile -Folder $inbox -Name 'w.csv' -Line 'Tak;Artikel;Aantal', '', 'Wouters;Schild;6', ';;', 'Wouters;Tent 6p;2'

        $request = Import-ScoutRequest

        $request.ItemCount | Should -Be 2
        $request.Lines[0].LineNumber | Should -Be 3
        $request.Lines[1].LineNumber | Should -Be 5
    }

    It 'reads accented letters correctly, with and without BOM and in Windows-1252' -ForEach @(
        @{ Encoding = 'Utf8' }
        @{ Encoding = 'Utf8Bom' }
        @{ Encoding = 'Windows1252' }
    ) {
        $null = New-ScoutItem -Name 'Crêpepan' -WeightKg 1.5
        $null = New-TestRequestFile -Folder $inbox -Name 'w.csv' -Encoding $Encoding -Line 'Tak;Artikel;Aantal', 'Wouters;Crêpepan;2'

        (Import-ScoutRequest).Lines[0].ItemName | Should -Be 'Crêpepan'
    }

    It 'reads one file through -Path and through the pipeline' {
        $path = New-TestRequestFile -Folder $inbox -Name 'w.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6'

        (Import-ScoutRequest -Path $path).Branch | Should -Be 'Wouters'
        (Get-ChildItem -Path $inbox -Filter '*.csv' | Import-ScoutRequest).Branch | Should -Be 'Wouters'
    }

    It 'ignores files that are not CSV' {
        Set-Content -Path (Join-Path $inbox 'leesmij.txt') -Value 'not a request'

        Import-ScoutRequest | Should -BeNullOrEmpty
    }

    It 'returns nothing and no error for an empty inbox' {
        { Import-ScoutRequest -ErrorAction Stop } | Should -Not -Throw
        Import-ScoutRequest | Should -BeNullOrEmpty
    }

    It 'moves or changes no files' {
        $path = New-TestRequestFile -Folder $inbox -Name 'w.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6'
        $before = (Get-FileHash -Path $path).Hash

        $null = Import-ScoutRequest

        $path | Should -Exist
        (Get-FileHash -Path $path).Hash | Should -Be $before
    }
}

Describe 'Import-ScoutRequest: invalid requests' {

    BeforeEach {
        $inbox = New-TestInbox
    }

    # Reads the inbox and returns the first error (the function itself continues).
    BeforeAll {
        function Get-ImportError {
            param([string] $Path)
            $errors = $null
            $null = Import-ScoutRequest -Path $Path -ErrorVariable errors -ErrorAction SilentlyContinue
            $errors | Select-Object -First 1
        }
    }

    It 'rejects an unknown branch' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal', 'Pioniers;Schild;6'

        $err = Get-ImportError -Path $path

        $err.FullyQualifiedErrorId | Should -BeLike 'RequestInvalid*'
        $err.Exception.Message | Should -BeLike "*branch 'Pioniers' does not exist*"
        $err.TargetObject | Should -Be $path
    }

    It 'rejects an item that is not in the catalogue, with its line number' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6', 'Wouters;Springkasteel;1'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike "*Line 3*'Springkasteel' is not in the catalogue*"
    }

    It 'rejects a quantity that is <Description>' -ForEach @(
        @{ Value = 'veel'; Description = 'not a number' }
        @{ Value = '2.5'; Description = 'not a whole number' }
        @{ Value = '0'; Description = 'zero' }
        @{ Value = '-3'; Description = 'negative' }
        @{ Value = ''; Description = 'empty' }
    ) {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal', "Wouters;Schild;$Value"

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike '*Line 2*quantity*'
    }

    It 'rejects a file with several branches' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6', 'Jonggivers;Schild;4'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike '*only be about one branch*'
    }

    It 'rejects an item that is listed twice in the same file' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6', 'Wouters;schild;2'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike "*Line 3*is already on line 2*"
    }

    It 'rejects a file without a column Tak if the file name <FileName> is not a branch' -ForEach @(
        @{ FileName = 'aanvraag.csv' }
        @{ FileName = 'Woutersen.csv' }
    ) {
        $path = New-TestRequestFile -Folder $inbox -Name $FileName -Line 'Artikel;Aantal', 'Schild;6'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike "*no column Tak*'$FileName' does not start with a known branch*"
    }

    It 'rejects a file without a required column' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel', 'Wouters;Schild'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike "*column 'Aantal' is missing*"
    }

    It 'rejects a file with only a header' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike '*no request lines*'
    }

    It 'rejects an empty file' {
        $path = Join-Path $inbox 'leeg.csv'
        [System.IO.File]::WriteAllText($path, '')

        (Get-ImportError -Path $path).FullyQualifiedErrorId | Should -BeLike 'RequestInvalid*'
    }

    It 'rejects a header with a duplicate column' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal;Aantal', 'Wouters;Schild;6;7'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike "*column 'Aantal' appears more than once*"
    }

    It 'rejects an activity that does not exist' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal;Activiteit', 'Wouters;Schild;6;Winterkamp'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike "*activity 'Winterkamp' does not exist*"
    }

    It 'rejects a branch that does not take part in the activity' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal;Activiteit', 'Kapoenen;Schild;3;Zomerkamp 2027'

        (Get-ImportError -Path $path).Exception.Message | Should -BeLike "*'Kapoenen' does not take part in 'Zomerkamp 2027'*"
    }

    It 'reports all problems of a file at once' {
        $path = New-TestRequestFile -Folder $inbox -Name 'x.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Springkasteel;1', 'Wouters;Schild;veel'

        $message = (Get-ImportError -Path $path).Exception.Message

        $message | Should -BeLike '*Line 2*'
        $message | Should -BeLike '*Line 3*'
    }

    It 'still processes the valid files if one file is invalid' {
        $null = New-TestRequestFile -Folder $inbox -Name 'a-fout.csv' -Line 'Tak;Artikel;Aantal', 'Pioniers;Schild;6'
        $null = New-TestRequestFile -Folder $inbox -Name 'b-wouters.csv' -Line 'Tak;Artikel;Aantal', 'Wouters;Schild;6'

        $errors = $null
        $requests = Import-ScoutRequest -ErrorVariable errors -ErrorAction SilentlyContinue

        $requests | Should -HaveCount 1
        $requests.Branch | Should -Be 'Wouters'
        $errors | Should -HaveCount 1
        $errors[0].TargetObject | Should -BeLike '*a-fout.csv'
    }

    It 'gives an error if the path does not exist' {
        $err = Get-ImportError -Path (Join-Path $inbox 'bestaat-niet.csv')

        $err.FullyQualifiedErrorId | Should -BeLike 'RequestPathNotFound*'
    }
}

Describe 'Import-ScoutRequest: configuration' {

    It 'gives a terminating error if no inbox is configured and no -Path is given' {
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

Describe 'Import-ScoutRequest: time of submission' {

    It 'stores in SubmittedAt when the file was last saved' {
        $inbox = New-TestInbox
        $path = New-TestRequestFile -Folder $inbox -Name 'wouters.csv' -Line 'Artikel;Aantal', 'Schild;6'
        $savedAt = [datetime]'2026-12-20 09:15'
        [System.IO.File]::SetLastWriteTime($path, $savedAt)

        (Import-ScoutRequest -Path $path).SubmittedAt | Should -Be $savedAt
    }
}

Describe 'Example requests in examples/aanvragen' {

    It 'reads the valid examples and rejects the example with errors' {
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
