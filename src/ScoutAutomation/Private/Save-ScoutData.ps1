function Save-ScoutData {
    <#
    .SYNOPSIS
        Schrijft alle records van een gegevenstype veilig weg naar het JSON-bestand.
    .DESCRIPTION
        Drie beschermingen tegen gegevensverlies:
          1. Lock     : slechts één proces tegelijk mag schrijven (Lock-ScoutDataFile).
          2. Versie   : als het bestand gewijzigd is sinds Read-ScoutData, wordt er NIET
                        geschreven (anders zouden de wijzigingen van iemand anders verloren gaan).
          3. Atomisch : eerst naar een tijdelijk bestand schrijven en dat daarna in één stap
                        vervangen, zodat een crash nooit een half geschreven bestand achterlaat.
        Deze functie gebruikt bewust .NET-methoden in plaats van cmdlets zoals Move-Item:
        die zouden -WhatIf en -Confirm van de aanroeper overnemen en opnieuw vragen stellen.
        De publieke functie beslist via ShouldProcess OF er opgeslagen wordt.
    .OUTPUTS
        De nieuwe versie (hash) van het bestand.
    .EXAMPLE
        $data = Read-ScoutData -Entity Item
        $data.Items.Add($newItem)
        Save-ScoutData -Entity Item -Items $data.Items -ExpectedVersion $data.Version
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Branch', 'Item', 'Stock', 'Activity')]
        [string]
        $Entity,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]
        $Items,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]
        $ExpectedVersion
    )

    $path = Get-ScoutDataFilePath -Entity $Entity
    $lock = Lock-ScoutDataFile -Path $path -TimeoutSeconds $script:ScoutConfig.Storage.LockTimeoutSeconds

    try {
        $currentVersion = Get-ScoutFileVersion -Path $path
        if ($currentVersion -ne $ExpectedVersion) {
            throw (New-ScoutErrorRecord -ErrorId 'DataFileChanged' -Category WriteError -TargetObject $path `
                    -Message "Het gegevensbestand '$path' werd intussen door iemand anders gewijzigd. Er werd niets opgeslagen, voer de opdracht opnieuw uit.")
        }

        $records = @($Items | ConvertTo-ScoutRecord -Entity $Entity)
        $json = ConvertTo-Json -InputObject $records -Depth 5

        $tempPath = "$path.tmp"
        [System.IO.File]::WriteAllText($tempPath, $json, [System.Text.UTF8Encoding]::new($false))

        if (Test-Path -LiteralPath $path -PathType Leaf) {
            # [NullString]::Value in plaats van $null: PowerShell zet $null om naar een lege
            # string bij een .NET-parameter van het type string, en Replace weigert "".
            [System.IO.File]::Replace($tempPath, $path, [NullString]::Value)
        }
        else {
            [System.IO.File]::Move($tempPath, $path)
        }

        Write-Verbose "$($Items.Count) record(s) opgeslagen in '$path'."
        Get-ScoutFileVersion -Path $path
    }
    finally {
        # Lock altijd vrijgeven, ook als er iets misliep.
        $lock.Dispose()
    }
}
