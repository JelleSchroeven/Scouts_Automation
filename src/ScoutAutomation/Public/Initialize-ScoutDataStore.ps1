function Initialize-ScoutDataStore {
    <#
    .SYNOPSIS
        Maakt de datamap en lege gegevensbestanden aan als ze nog niet bestaan.
    .DESCRIPTION
        Zet de opslag klaar voor een nieuwe installatie: de datamap uit de configuratie
        en een leeg JSON-bestand voor takken, catalogus, voorraad en activiteiten.
        Staan Paths.Inbox, Paths.Archive (verwerkte aanvragen) en Paths.Rejected
        (quarantaine) in de configuratie, dan worden ook die mappen aangemaakt. In
        productie staan ze op de gedeelde SMB-share.
        Bestaande bestanden worden nooit overschreven, dus de opdracht is veilig om
        meerdere keren uit te voeren.
    .EXAMPLE
        Initialize-ScoutDataStore -WhatIf

        Toont welke mappen en bestanden aangemaakt zouden worden, zonder iets te doen.
    .EXAMPLE
        Initialize-ScoutDataStore -Verbose

        Maakt ontbrekende mappen en bestanden aan en toont wat er gebeurt.
    .LINK
        Import-ScoutConfiguration
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType([void])]
    param()

    try {
        $config = Get-ScoutConfiguration
    }
    catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }

    $dataPath = $config.Paths.Data
    if (-not (Test-Path -LiteralPath $dataPath -PathType Container)) {
        if ($PSCmdlet.ShouldProcess($dataPath, 'Datamap aanmaken')) {
            try {
                # -WhatIf/-Confirm al afgehandeld door ShouldProcess hierboven.
                $null = New-Item -Path $dataPath -ItemType Directory -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
            }
            catch {
                $PSCmdlet.ThrowTerminatingError((New-ScoutErrorRecord -ErrorId 'DataFolderCreateFailed' -Category WriteError `
                            -TargetObject $dataPath -Exception $_.Exception -Message "Kan de datamap '$dataPath' niet aanmaken: $($_.Exception.Message)"))
            }
        }
    }

    foreach ($entity in $script:ScoutEntity.Keys) {
        $filePath = Join-Path -Path $dataPath -ChildPath $script:ScoutEntity[$entity].FileName
        if (Test-Path -LiteralPath $filePath -PathType Leaf) {
            Write-Verbose "'$filePath' bestaat al, niets gewijzigd."
            continue
        }
        if ($PSCmdlet.ShouldProcess($filePath, 'Leeg gegevensbestand aanmaken')) {
            try {
                [System.IO.File]::WriteAllText($filePath, '[]', [System.Text.UTF8Encoding]::new($false))
                Write-Verbose "'$filePath' aangemaakt."
            }
            catch {
                $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'DataFileCreateFailed' -Category WriteError `
                            -TargetObject $filePath -Exception $_.Exception -Message "Kan '$filePath' niet aanmaken: $($_.Exception.Message)"))
            }
        }
    }

    # Mappen voor de aanvragen: inbox, verwerkt (Archive) en quarantaine (Rejected).
    foreach ($folderKey in 'Inbox', 'Archive', 'Rejected') {
        $folderPath = Get-ScoutPropertyValue -InputObject $config.Paths -Name $folderKey
        if (-not $folderPath -or (Test-Path -LiteralPath $folderPath -PathType Container)) {
            continue
        }
        if ($PSCmdlet.ShouldProcess($folderPath, "Map aanmaken ($folderKey)")) {
            try {
                $null = New-Item -Path $folderPath -ItemType Directory -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
                Write-Verbose "'$folderPath' aangemaakt."
            }
            catch {
                $PSCmdlet.WriteError((New-ScoutErrorRecord -ErrorId 'FolderCreateFailed' -Category WriteError `
                            -TargetObject $folderPath -Exception $_.Exception -Message "Kan de map '$folderPath' niet aanmaken: $($_.Exception.Message)"))
            }
        }
    }
}
