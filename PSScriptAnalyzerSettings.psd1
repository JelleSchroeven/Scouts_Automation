# Instellingen voor PSScriptAnalyzer (statische codecontrole).
# Gebruik: Invoke-ScriptAnalyzer -Path .\src -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
@{
    # Informatieve meldingen (zoals PSUseOutputTypeCorrectly, dat een List als uitvoertype
    # ziet terwijl PowerShell de elementen ervan doorgeeft) worden niet getoond.
    Severity     = @('Error', 'Warning')

    # Extra controles bovenop de standaardregels.
    IncludeDefaultRules = $true
    Rules        = @{
        PSUseCompatibleSyntax = @{
            Enable         = $true
            TargetVersions = @('5.1', '7.4')
        }
    }
}
