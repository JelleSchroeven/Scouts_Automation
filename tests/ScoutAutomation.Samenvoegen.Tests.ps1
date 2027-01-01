#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
<#
    Pester tests for combining requests using the highest-request rule (Merge-ScoutRequest).

    Run from the repository root:
        Invoke-Pester -Path .\tests -Output Detailed

    These tests build the requests directly in memory, in the same shape that
    Import-ScoutRequest returns. No CSV files, data folder or configuration are needed:
    a failure in these tests is caused by the highest-request rule, not by the import.
#>
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '',
    Justification = 'Pester: variables from BeforeAll are used in It blocks.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
    Justification = 'Test helper that only builds an object in memory.')]
param()

BeforeAll {
    $modulePath = "$PSScriptRoot/../src/ScoutAutomation/ScoutAutomation.psd1"
    Import-Module -Name $modulePath -Force

    # Builds a request from one branch, as Import-ScoutRequest returns it.
    # -Line is a hashtable item -> quantity, for example @{ 'Schild' = 6; 'Tent 6p' = 2 }.
    function New-TestRequest {
        param(
            [string] $Branch,
            [hashtable] $Line,
            [string] $Activity = 'Zomerkamp 2027',
            [datetime] $SubmittedAt = '2027-06-01 10:00'
        )
        $lineNumber = 1
        $lines = foreach ($itemName in ($Line.Keys | Sort-Object)) {
            $lineNumber++
            [pscustomobject]@{
                PSTypeName = 'ScoutAutomation.RequestLine'
                Branch     = $Branch
                ItemName   = $itemName
                Quantity   = [int]$Line[$itemName]
                LineNumber = $lineNumber
            }
        }
        $lines = @($lines)
        [pscustomobject]@{
            PSTypeName   = 'ScoutAutomation.Request'
            Branch       = $Branch
            BranchSource = 'Column'
            Activity     = $Activity
            FileName     = "$($Branch.ToLowerInvariant()).csv"
            SourcePath   = "TestDrive:\inbox\$($Branch.ToLowerInvariant()).csv"
            Lines        = $lines
            ItemCount    = $lines.Count
            SubmittedAt  = $SubmittedAt
            ImportedAt   = Get-Date
        }
    }
}

AfterAll {
    Remove-Module -Name ScoutAutomation -Force -ErrorAction SilentlyContinue
}

Describe 'Merge-ScoutRequest: highest-request rule' {

    It 'takes the highest quantity on overlap and remembers which branch asked for it' {
        $wouters = New-TestRequest -Branch 'Wouters' -Line @{ 'Schild' = 6 }
        $jonggivers = New-TestRequest -Branch 'Jonggivers' -Line @{ 'Schild' = 4 }

        $result = @($wouters, $jonggivers | Merge-ScoutRequest)

        $result.Count | Should -Be 1
        $result[0].PSObject.TypeNames | Should -Contain 'ScoutAutomation.MergedRequestLine'
        $result[0].Activity | Should -Be 'Zomerkamp 2027'
        $result[0].ItemName | Should -Be 'Schild'
        $result[0].Quantity | Should -Be 6 -Because 'the highest-request rule takes the highest quantity, not the sum (10)'
        $result[0].HighestRequestBy | Should -Be @('Wouters')
    }

    It 'lists every branch that asked for the item in RequestedBy, also with a lower quantity' {
        $wouters = New-TestRequest -Branch 'Wouters' -Line @{ 'Schild' = 6; 'Tent 6p' = 2 }
        $woutersNewer = New-TestRequest -Branch 'Wouters' -Line @{ 'Schild' = 7 } -SubmittedAt '2027-06-02 10:00'
        $jonggivers = New-TestRequest -Branch 'Jonggivers' -Line @{ 'Schild' = 4 }

        $result = @($wouters, $woutersNewer, $jonggivers | Merge-ScoutRequest)

        $result[0].RequestedBy | Should -Be @('Jonggivers', 'Wouters') -Because 'two requests from one branch list it once'
        $result[0].HighestRequestBy | Should -Be @('Wouters') -Because 'this property keeps its old meaning'
        $result[1].RequestedBy | Should -Be @('Wouters')
    }

    It 'returns every item of a single branch unchanged, sorted by item, without warnings' {
        $wouters = New-TestRequest -Branch 'Wouters' -Line @{ 'Tent 6p' = 2; 'Schild' = 6 }

        $result = @($wouters | Merge-ScoutRequest -WarningVariable warnings)

        $result.Count | Should -Be 2
        $result[0].ItemName | Should -Be 'Schild'
        $result[0].Quantity | Should -Be 6
        $result[0].HighestRequestBy | Should -Be @('Wouters')
        $result[1].ItemName | Should -Be 'Tent 6p'
        $result[1].Quantity | Should -Be 2
        $result[1].HighestRequestBy | Should -Be @('Wouters')
        $warnings.Count | Should -Be 0 -Because 'one branch can never tie with itself'
    }

    It 'returns nothing and no error for an empty inbox' {
        $fromPipeline = @(@() | Merge-ScoutRequest -ErrorVariable pipelineErrors)
        $fromParameter = @(Merge-ScoutRequest -Request @() -ErrorVariable parameterErrors)

        $fromPipeline.Count | Should -Be 0
        $fromParameter.Count | Should -Be 0
        $pipelineErrors.Count | Should -Be 0
        $parameterErrors.Count | Should -Be 0
    }

    It 'lists all tied branches alphabetically and warns once on a tie' {
        $wouters = New-TestRequest -Branch 'Wouters' -Line @{ 'Schild' = 6 }
        $jonggivers = New-TestRequest -Branch 'Jonggivers' -Line @{ 'Schild' = 6 }

        $result = @($wouters, $jonggivers | Merge-ScoutRequest -WarningVariable warnings -WarningAction SilentlyContinue)

        $result.Count | Should -Be 1
        $result[0].Quantity | Should -Be 6
        $result[0].HighestRequestBy | Should -Be @('Jonggivers', 'Wouters') -Because 'tied branches are sorted, whatever the order of the files'
        $warnings.Count | Should -Be 1
        $warnings[0].Message | Should -Match 'Jonggivers, Wouters'
    }

    It 'applies the highest-request rule per activity, so each activity starts from zero' {
        $camp = New-TestRequest -Branch 'Wouters' -Line @{ 'Schild' = 6 } -Activity 'Zomerkamp 2027'
        $weekend = New-TestRequest -Branch 'Jonggivers' -Line @{ 'Schild' = 9 } -Activity 'Weekend maart'

        $result = @($camp, $weekend | Merge-ScoutRequest)

        $result.Count | Should -Be 2 -Because 'the same item in two activities gives two results'
        $result[0].Activity | Should -Be 'Weekend maart'
        $result[0].Quantity | Should -Be 9
        $result[0].HighestRequestBy | Should -Be @('Jonggivers')
        $result[1].Activity | Should -Be 'Zomerkamp 2027'
        $result[1].Quantity | Should -Be 6 -Because 'the 9 shields of the weekend do not count for the camp'
        $result[1].HighestRequestBy | Should -Be @('Wouters')
    }

    It 'uses the newest quantity and warns when a branch lowers it, whatever the order of the files' {
        $first = New-TestRequest -Branch 'Wouters' -Line @{ 'Schild' = 6 } -SubmittedAt '2027-06-01 10:00'
        $correction = New-TestRequest -Branch 'Wouters' -Line @{ 'Schild' = 4 } -SubmittedAt '2027-06-02 10:00'

        # The newest request comes first here: the time counts, not the order.
        $result = @($correction, $first | Merge-ScoutRequest -WarningVariable warnings -WarningAction SilentlyContinue)

        $result.Count | Should -Be 1
        $result[0].Quantity | Should -Be 4
        $result[0].HighestRequestBy | Should -Be @('Wouters')
        $warnings.Count | Should -Be 1
        $warnings[0].Message | Should -Be "Wouters: you lowered the amount of 'Schild' you need for activity 'Zomerkamp 2027' from 6 to 4. Are you sure?"
    }

    It 'gives the highest request to another branch after a branch lowers its quantity' {
        $first = New-TestRequest -Branch 'Wouters' -Line @{ 'Schild' = 6 } -SubmittedAt '2027-06-01 10:00'
        $correction = New-TestRequest -Branch 'Wouters' -Line @{ 'Schild' = 4 } -SubmittedAt '2027-06-02 10:00'
        $jonggivers = New-TestRequest -Branch 'Jonggivers' -Line @{ 'Schild' = 5 }

        $result = @($first, $correction, $jonggivers | Merge-ScoutRequest -WarningAction SilentlyContinue)

        $result[0].Quantity | Should -Be 5
        $result[0].HighestRequestBy | Should -Be @('Jonggivers')
    }

    It 'does not warn when a branch raises or repeats its quantity' {
        $first = New-TestRequest -Branch 'Wouters' -Line @{ 'Schild' = 4; 'Tent 6p' = 2 } -SubmittedAt '2027-06-01 10:00'
        $second = New-TestRequest -Branch 'Wouters' -Line @{ 'Schild' = 6; 'Tent 6p' = 2 } -SubmittedAt '2027-06-02 10:00'

        $result = @($first, $second | Merge-ScoutRequest -WarningVariable warnings -WarningAction SilentlyContinue)

        $result[0].Quantity | Should -Be 6
        $result[1].HighestRequestBy | Should -Be @('Wouters')
        $warnings.Count | Should -Be 0
    }

    It 'keeps an item that is missing from the newer request' {
        $first = New-TestRequest -Branch 'Wouters' -Line @{ 'Schild' = 6; 'Tent 6p' = 2 } -SubmittedAt '2027-06-01 10:00'
        $second = New-TestRequest -Branch 'Wouters' -Line @{ 'Schild' = 7 } -SubmittedAt '2027-06-02 10:00'

        $result = @($first, $second | Merge-ScoutRequest)

        $result.ItemName | Should -Be @('Schild', 'Tent 6p')
        $result.Quantity | Should -Be @(7, 2)
    }

    It 'does not compare quantities of the same branch in different activities' {
        $camp = New-TestRequest -Branch 'Wouters' -Line @{ 'Schild' = 6 } -SubmittedAt '2027-06-01 10:00'
        $weekend = New-TestRequest -Branch 'Wouters' -Line @{ 'Schild' = 2 } -Activity 'Weekend maart' -SubmittedAt '2027-06-02 10:00'

        $result = @($camp, $weekend | Merge-ScoutRequest -WarningVariable warnings -WarningAction SilentlyContinue)

        $result.Quantity | Should -Be @(2, 6)
        $warnings.Count | Should -Be 0
    }
}
