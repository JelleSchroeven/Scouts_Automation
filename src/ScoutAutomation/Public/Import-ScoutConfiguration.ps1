function Import-ScoutConfiguration {
    <#
    .SYNOPSIS
        Laadt het configuratiebestand van ScoutAutomation.
    .DESCRIPTION
        Leest een JSON-configuratiebestand, controleert de inhoud en maakt het de actieve
        configuratie voor deze PowerShell-sessie. Relatieve paden in het bestand worden
        omgezet naar volledige paden, vertrekkend vanaf de map van het configuratiebestand.
        Zo werkt dezelfde configuratie op elk toestel, ongeacht de huidige map.

        Bij het laden van de module wordt config/ScoutAutomation.config.json automatisch
        geladen (of het bestand in de omgevingsvariabele SCOUTAUTOMATION_CONFIG).
    .PARAMETER Path
        Pad naar het JSON-configuratiebestand.
    .PARAMETER PassThru
        Geeft de geladen configuratie terug.
    .EXAMPLE
        Import-ScoutConfiguration -Path .\config\ScoutAutomation.config.json

        Laadt de standaardconfiguratie van de repository.
    .EXAMPLE
        Import-ScoutConfiguration -Path '\\nas\scouts\config.json' -PassThru

        Laadt een configuratie van een gedeelde map en toont het resultaat.
    .INPUTS
        System.String. Het pad kan via de pipeline doorgegeven worden (ook FileInfo van Get-ChildItem).
    .OUTPUTS
        ScoutAutomation.Configuration, enkel met -PassThru.
    .LINK
        Get-ScoutConfiguration
    #>
    [CmdletBinding()]
    [OutputType('ScoutAutomation.Configuration')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('FullName')]
        [ValidateNotNullOrEmpty()]
        [string]
        $Path,

        [Parameter()]
        [switch]
        $PassThru
    )

    process {
        try {
            $resolvedPath = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).ProviderPath
        }
        catch {
            $PSCmdlet.ThrowTerminatingError((New-ScoutErrorRecord -ErrorId 'ConfigurationNotFound' -Category ObjectNotFound `
                        -TargetObject $Path -Exception $_.Exception -Message "Configuratiebestand '$Path' niet gevonden."))
        }

        try {
            $raw = Get-Content -LiteralPath $resolvedPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        }
        catch {
            $PSCmdlet.ThrowTerminatingError((New-ScoutErrorRecord -ErrorId 'ConfigurationInvalid' -Category InvalidData `
                        -TargetObject $resolvedPath -Exception $_.Exception `
                        -Message "Configuratiebestand '$resolvedPath' bevat geen geldige JSON: $($_.Exception.Message)"))
        }

        $configFolder = Split-Path -Path $resolvedPath -Parent
        $problems = [System.Collections.Generic.List[string]]::new()

        # Paden: 'Data' is verplicht, andere mappen (Inbox, Reports, ...) zijn optioneel
        # en worden door latere onderdelen van de module gebruikt.
        $paths = [ordered]@{}
        $rawPaths = Get-ScoutPropertyValue -InputObject $raw -Name 'Paths'
        if ($null -ne $rawPaths) {
            foreach ($property in $rawPaths.PSObject.Properties) {
                if ([string]::IsNullOrWhiteSpace([string]$property.Value)) {
                    $problems.Add("Paths.$($property.Name) is leeg.")
                    continue
                }
                # Combine laat absolute paden (C:\..., \\server\share) ongemoeid.
                $combined = [System.IO.Path]::Combine($configFolder, [string]$property.Value)
                $paths[$property.Name] = [System.IO.Path]::GetFullPath($combined)
            }
        }
        if (-not $paths.Contains('Data')) {
            $problems.Add('Paths.Data ontbreekt (map voor catalogus, voorraad, takken en activiteiten).')
        }

        $truck = Get-ScoutPropertyValue -InputObject $raw -Name 'Truck'
        $maxLoadKg = [double](Get-ScoutPropertyValue -InputObject $truck -Name 'MaxLoadKg' -Default 0)
        $warningPercent = [double](Get-ScoutPropertyValue -InputObject $truck -Name 'WarningThresholdPercent' -Default 90)
        if ($maxLoadKg -le 0) {
            $problems.Add('Truck.MaxLoadKg moet groter zijn dan 0.')
        }
        if ($warningPercent -le 0 -or $warningPercent -gt 100) {
            $problems.Add('Truck.WarningThresholdPercent moet tussen 1 en 100 liggen.')
        }

        $storage = Get-ScoutPropertyValue -InputObject $raw -Name 'Storage'
        $lockTimeout = [int](Get-ScoutPropertyValue -InputObject $storage -Name 'LockTimeoutSeconds' -Default 10)
        if ($lockTimeout -lt 1 -or $lockTimeout -gt 300) {
            $problems.Add('Storage.LockTimeoutSeconds moet tussen 1 en 300 liggen.')
        }

        if ($problems.Count -gt 0) {
            $message = "Configuratiebestand '$resolvedPath' is ongeldig:`n - " + ($problems -join "`n - ")
            $PSCmdlet.ThrowTerminatingError((New-ScoutErrorRecord -ErrorId 'ConfigurationInvalid' -Category InvalidData `
                        -TargetObject $resolvedPath -Message $message))
        }

        $script:ScoutConfig = [pscustomobject]@{
            PSTypeName = 'ScoutAutomation.Configuration'
            SourcePath = $resolvedPath
            Paths      = [pscustomobject]$paths
            Truck      = [pscustomobject]@{
                MaxLoadKg               = $maxLoadKg
                WarningThresholdPercent = $warningPercent
            }
            Storage    = [pscustomobject]@{
                LockTimeoutSeconds = $lockTimeout
            }
        }
        Write-Verbose "Configuratie geladen uit '$resolvedPath'. Datamap: '$($paths['Data'])'."

        if ($PassThru) {
            $script:ScoutConfig
        }
    }
}
