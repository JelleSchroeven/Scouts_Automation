@{
    RootModule           = 'ScoutAutomation.psm1'
    ModuleVersion        = '0.2.0'
    GUID                 = '12aea58a-182f-4bd3-a1f4-aa714290bd8d'
    Author               = 'Jelle Schroeven'
    CompanyName          = 'Erasmushogeschool Brussel'
    Copyright            = '(c) 2026 Jelle Schroeven'
    Description          = 'Automates material requests, stock and load weight for scout camps.'

    # Runs on Windows PowerShell 5.1 (installed on every Windows machine) and PowerShell 7.
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')

    # Explicit lists instead of wildcards: faster loading and a clear public contract.
    FunctionsToExport    = @(
        # Configuration and storage
        'Import-ScoutConfiguration'
        'Get-ScoutConfiguration'
        'Initialize-ScoutDataStore'

        # Branches
        'Get-ScoutBranch'
        'New-ScoutBranch'
        'Set-ScoutBranch'
        'Remove-ScoutBranch'

        # Material items (catalogue)
        'Get-ScoutItem'
        'New-ScoutItem'
        'Set-ScoutItem'
        'Remove-ScoutItem'

        # Stock
        'Get-ScoutStock'
        'Set-ScoutStock'

        # Activities
        'Get-ScoutActivity'
        'New-ScoutActivity'
        'Set-ScoutActivity'
        'Remove-ScoutActivity'

        # Material requests from the branches
        'Import-ScoutRequest'
        'Receive-ScoutRequest'
        'Merge-ScoutRequest'
        'Test-ScoutStock'
        'Test-ScoutTruckLoad'

        # Reports
        'Export-ScoutReport'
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
