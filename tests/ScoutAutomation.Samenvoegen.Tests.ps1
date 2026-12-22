#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
<#
    Pester tests for combining requests using the MAX rule (Merge-ScoutRequest).

    Run from the repository root:
        Invoke-Pester -Path .\tests -Output Detailed

    These tests build the requests directly in memory, in the same shape that
    Import-ScoutRequest returns. No CSV files, data folder or configuration are needed:
    a failure in these tests is caused by the MAX rule, not by the import.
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
            [string] $Activity = 'Zomerkamp 2027'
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
            ImportedAt   = Get-Date
        }
    }
}

AfterAll {
    Remove-Module -Name ScoutAutomation -Force -ErrorAction SilentlyContinue
}

Describe 'Merge-ScoutRequest: MAX rule' {

    It 'takes the highest quantity on overlap and remembers which branch asked for it' {
        $wouters = New-TestRequest -Branch 'Wouters' -Line @{ 'Schild' = 6 }
        $jonggivers = New-TestRequest -Branch 'Jonggivers' -Line @{ 'Schild' = 4 }

        $result = @($wouters, $jonggivers | Merge-ScoutRequest)

        $result.Count | Should -Be 1
        $result[0].PSObject.TypeNames | Should -Contain 'ScoutAutomation.MergedRequestLine'
        $result[0].Activity | Should -Be 'Zomerkamp 2027'
        $result[0].ItemName | Should -Be 'Schild'
        $result[0].Quantity | Should -Be 6 -Because 'the MAX rule takes the highest quantity, not the sum (10)'
        $result[0].MaxBranch | Should -Be @('Wouters')
    }
}
