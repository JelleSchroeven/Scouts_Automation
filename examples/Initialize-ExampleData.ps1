<#
.SYNOPSIS
    Vult de datamap met voorbeeldgegevens om de module uit te proberen.
.DESCRIPTION
    Maakt de opslag aan en leest de voorbeeld-CSV's in deze map in via de pipeline.
    Bestaande gegevens blijven behouden: dubbele namen geven een foutmelding per record,
    de rest wordt gewoon toegevoegd. Ondersteunt -WhatIf.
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
