@{
    RootModule           = 'ScoutAutomation.psm1'
    ModuleVersion        = '0.2.0'
    GUID                 = '12aea58a-182f-4bd3-a1f4-aa714290bd8d'
    Author               = 'Jelle Schroeven'
    CompanyName          = 'Erasmushogeschool Brussel'
    Copyright            = '(c) 2026 Jelle Schroeven'
    Description          = 'Automatisering van materiaalaanvragen, voorraad en laadgewicht voor scoutskampen.'

    # Werkt op Windows PowerShell 5.1 (standaard op elk Windows-toestel) en PowerShell 7.
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')

    # Expliciete lijsten in plaats van wildcards: sneller laden en een duidelijk publiek contract.
    FunctionsToExport    = @(
        # Configuratie en opslag
        'Import-ScoutConfiguration'
        'Get-ScoutConfiguration'
        'Initialize-ScoutDataStore'

        # Takken
        'Get-ScoutBranch'
        'New-ScoutBranch'
        'Set-ScoutBranch'
        'Remove-ScoutBranch'

        # Materiaalartikelen (catalogus)
        'Get-ScoutItem'
        'New-ScoutItem'
        'Set-ScoutItem'
        'Remove-ScoutItem'

        # Voorraad
        'Get-ScoutStock'
        'Set-ScoutStock'

        # Activiteiten
        'Get-ScoutActivity'
        'New-ScoutActivity'
        'Set-ScoutActivity'
        'Remove-ScoutActivity'

        # Materiaalaanvragen van de takken
        'Import-ScoutRequest'
        'Receive-ScoutRequest'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()

    PrivateData          = @{
        PSData = @{
            Tags       = @('Scouts', 'Automation', 'Inventory')
            ProjectUri = 'https://github.com/JelleSchroeven/Scouts_Automation'
        }
    }
}
