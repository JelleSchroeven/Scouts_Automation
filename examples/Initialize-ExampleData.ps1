<#
.SYNOPSIS
    Fills the data folder with example data to try out the module.
.DESCRIPTION
    Creates the storage and reads the example CSVs in this folder through the pipeline.
    Existing data is kept: duplicate names give an error per record, the rest is simply
    added. Supports -WhatIf.
.EXAMPLE
    .\examples\Initialize-ExampleData.ps1 -WhatIf
.EXAMPLE
    .\examples\Initialize-ExampleData.ps1 -Verbose
#>
[CmdletBinding(SupportsShouldProcess)]
param()

$modulePath = Join-Path -Path $PSScriptRoot -ChildPath '../src/ScoutAutomation/ScoutAutomation.psd1'
Import-Module -Name $modulePath -Force

Initialize-ScoutDataStore

Import-Csv -Path (Join-Path -Path $PSScriptRoot -ChildPath 'takken.csv') -Delimiter ';' | New-ScoutBranch | Out-Null
Import-Csv -Path (Join-Path -Path $PSScriptRoot -ChildPath 'catalogus.csv') -Delimiter ';' | New-ScoutItem | Out-Null
Import-Csv -Path (Join-Path -Path $PSScriptRoot -ChildPath 'voorraad.csv') -Delimiter ';' | Set-ScoutStock

New-ScoutActivity -Name 'Zomerkamp 2027' -StartDate '2027-07-21' -EndDate '2027-07-31' -Location 'Bütgenbach' `
    -Branch 'Wouters', 'Jonggivers' | Out-Null

Get-ScoutStock -IncludeMissing | Format-Table -AutoSize
