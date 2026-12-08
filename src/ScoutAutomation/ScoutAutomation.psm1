#Requires -Version 5.1
Set-StrictMode -Version Latest

# Beschrijving van elk gegevenstype dat de module beheert.
# FileName    : JSON-bestand in de datamap
# KeyProperty : unieke sleutel (hoofdletterongevoelig)
# TypeName    : PSTypeName van de objecten die de functies teruggeven
$script:ScoutEntity = @{
    Branch   = @{ FileName = 'branches.json';   KeyProperty = 'Name';     TypeName = 'ScoutAutomation.Branch' }
    Item     = @{ FileName = 'catalog.json';    KeyProperty = 'Name';     TypeName = 'ScoutAutomation.Item' }
    Stock    = @{ FileName = 'stock.json';      KeyProperty = 'ItemName'; TypeName = 'ScoutAutomation.Stock' }
    Activity = @{ FileName = 'activities.json'; KeyProperty = 'Name';     TypeName = 'ScoutAutomation.Activity' }
}

# Actieve configuratie van deze sessie (gevuld door Import-ScoutConfiguration).
$script:ScoutConfig = $null

# Eerst de interne hulpfuncties, daarna de publieke functies laden.
# Eén functie per bestand, de bestandsnaam is de functienaam.
foreach ($folder in 'Private', 'Public') {
    $folderPath = Join-Path -Path $PSScriptRoot -ChildPath $folder
    foreach ($file in Get-ChildItem -Path $folderPath -Filter '*.ps1' -File) {
        . $file.FullName
    }
}

# Standaardconfiguratie laden als die bestaat.
# Volgorde: omgevingsvariabele SCOUTAUTOMATION_CONFIG, daarna config/ in de repository.
$defaultConfigPath = $env:SCOUTAUTOMATION_CONFIG
if (-not $defaultConfigPath) {
    $defaultConfigPath = "$PSScriptRoot/../../config/ScoutAutomation.config.json"
}
if (Test-Path -LiteralPath $defaultConfigPath -PathType Leaf) {
    Import-ScoutConfiguration -Path $defaultConfigPath
}
else {
    Write-Verbose "Geen standaardconfiguratie gevonden op '$defaultConfigPath'. Gebruik Import-ScoutConfiguration."
}
