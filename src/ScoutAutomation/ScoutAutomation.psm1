#Requires -Version 5.1
Set-StrictMode -Version Latest

# Description of every data type the module manages.
# FileName    : JSON file in the data folder
# KeyProperty : unique key (case-insensitive)
# TypeName    : PSTypeName of the objects the functions return
$script:ScoutEntity = @{
    Branch   = @{ FileName = 'branches.json';   KeyProperty = 'Name';     TypeName = 'ScoutAutomation.Branch' }
    Item     = @{ FileName = 'catalog.json';    KeyProperty = 'Name';     TypeName = 'ScoutAutomation.Item' }
    Stock    = @{ FileName = 'stock.json';      KeyProperty = 'ItemName'; TypeName = 'ScoutAutomation.Stock' }
    Activity = @{ FileName = 'activities.json'; KeyProperty = 'Name';     TypeName = 'ScoutAutomation.Activity' }
}

# Active configuration of this session (filled by Import-ScoutConfiguration).
$script:ScoutConfig = $null

# Load the internal helper functions first, then the public functions.
# One function per file, the file name is the function name.
foreach ($folder in 'Private', 'Public') {
    $folderPath = Join-Path -Path $PSScriptRoot -ChildPath $folder
    foreach ($file in Get-ChildItem -Path $folderPath -Filter '*.ps1' -File) {
        . $file.FullName
    }
}

# Load the default configuration if there is one.
# Order: environment variable SCOUTAUTOMATION_CONFIG, then config/ in the repository.
$defaultConfigPath = $env:SCOUTAUTOMATION_CONFIG
if (-not $defaultConfigPath) {
    $defaultConfigPath = "$PSScriptRoot/../../config/ScoutAutomation.config.json"
}
if (Test-Path -LiteralPath $defaultConfigPath -PathType Leaf) {
    Import-ScoutConfiguration -Path $defaultConfigPath
}
else {
    Write-Verbose "No default configuration found at '$defaultConfigPath'. Use Import-ScoutConfiguration."
}
