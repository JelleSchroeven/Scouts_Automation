function Import-ScoutConfiguration {
    <#
    .SYNOPSIS
        Loads the configuration file of ScoutAutomation.
    .DESCRIPTION
        Reads a JSON configuration file, checks its contents and makes it the active
        configuration of this PowerShell session. Relative paths in the file are converted to
        full paths, starting from the folder of the configuration file. That way the same
        configuration works on every machine, whatever the current folder is.

        When the module is loaded, config/ScoutAutomation.config.json is loaded automatically
        (or the file in the environment variable SCOUTAUTOMATION_CONFIG).
    .PARAMETER Path
        Path to the JSON configuration file.
    .PARAMETER PassThru
        Returns the loaded configuration.
    .EXAMPLE
        Import-ScoutConfiguration -Path .\config\ScoutAutomation.config.json

        Loads the default configuration of the repository.
    .EXAMPLE
        Import-ScoutConfiguration -Path '\\nas\scouts\config.json' -PassThru

        Loads a configuration from a shared folder and shows the result.
    .INPUTS
        System.String. The path can be passed through the pipeline (also FileInfo from Get-ChildItem).
    .OUTPUTS
        ScoutAutomation.Configuration, only with -PassThru.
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
                        -TargetObject $Path -Exception $_.Exception -Message "Configuration file '$Path' not found."))
        }

        try {
            $raw = Get-Content -LiteralPath $resolvedPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        }
        catch {
            $PSCmdlet.ThrowTerminatingError((New-ScoutErrorRecord -ErrorId 'ConfigurationInvalid' -Category InvalidData `
                        -TargetObject $resolvedPath -Exception $_.Exception `
                        -Message "Configuration file '$resolvedPath' does not contain valid JSON: $($_.Exception.Message)"))
        }

        $configFolder = Split-Path -Path $resolvedPath -Parent
        $problems = [System.Collections.Generic.List[string]]::new()

        # Paths: 'Data' is required, other folders (Inbox, Reports, ...) are optional and
        # are used by later parts of the module.
        $paths = [ordered]@{}
        $rawPaths = Get-ScoutPropertyValue -InputObject $raw -Name 'Paths'
        if ($null -ne $rawPaths) {
            foreach ($property in $rawPaths.PSObject.Properties) {
                if ([string]::IsNullOrWhiteSpace([string]$property.Value)) {
                    $problems.Add("Paths.$($property.Name) is empty.")
                    continue
                }
                # Combine leaves absolute paths (C:\..., \\server\share) as they are.
                $combined = [System.IO.Path]::Combine($configFolder, [string]$property.Value)
                $paths[$property.Name] = [System.IO.Path]::GetFullPath($combined)
            }
        }
        if (-not $paths.Contains('Data')) {
            $problems.Add('Paths.Data is missing (folder for catalogue, stock, branches and activities).')
        }

        $truck = Get-ScoutPropertyValue -InputObject $raw -Name 'Truck'
        $maxLoadKg = [double](Get-ScoutPropertyValue -InputObject $truck -Name 'MaxLoadKg' -Default 0)
        $warningPercent = [double](Get-ScoutPropertyValue -InputObject $truck -Name 'WarningThresholdPercent' -Default 90)
        if ($maxLoadKg -le 0) {
            $problems.Add('Truck.MaxLoadKg must be greater than 0.')
        }
        if ($warningPercent -le 0 -or $warningPercent -gt 100) {
            $problems.Add('Truck.WarningThresholdPercent must be between 1 and 100.')
        }

        $storage = Get-ScoutPropertyValue -InputObject $raw -Name 'Storage'
        $lockTimeout = [int](Get-ScoutPropertyValue -InputObject $storage -Name 'LockTimeoutSeconds' -Default 10)
        if ($lockTimeout -lt 1 -or $lockTimeout -gt 300) {
            $problems.Add('Storage.LockTimeoutSeconds must be between 1 and 300.')
        }
        # How many backups of a data file to keep in Paths.Backups (Backup-ScoutDataFile).
        $backupRetention = [int](Get-ScoutPropertyValue -InputObject $storage -Name 'BackupRetentionCount' -Default 10)
        if ($backupRetention -lt 1 -or $backupRetention -gt 1000) {
            $problems.Add('Storage.BackupRetentionCount must be between 1 and 1000.')
        }

        if ($problems.Count -gt 0) {
            $message = "Configuration file '$resolvedPath' is invalid:`n - " + ($problems -join "`n - ")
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
                LockTimeoutSeconds   = $lockTimeout
                BackupRetentionCount = $backupRetention
            }
        }
        Write-Verbose "Configuration loaded from '$resolvedPath'. Data folder: '$($paths['Data'])'."

        if ($PassThru) {
            $script:ScoutConfig
        }
    }
}
