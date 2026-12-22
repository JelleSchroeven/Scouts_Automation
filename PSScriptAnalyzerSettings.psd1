# Settings for PSScriptAnalyzer (static code analysis).
# Usage: Invoke-ScriptAnalyzer -Path .\src -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
@{
    # Informational messages (such as PSUseOutputTypeCorrectly, which sees a List as the output
    # type while PowerShell passes on its elements) are not shown.
    Severity     = @('Error', 'Warning')

    # Extra checks on top of the default rules.
    IncludeDefaultRules = $true
    Rules        = @{
        PSUseCompatibleSyntax = @{
            Enable         = $true
            TargetVersions = @('5.1', '7.4')
        }
    }
}
