function Lock-ScoutDataFile {
    <#
    .SYNOPSIS
        Neemt een exclusieve lock op een gegevensbestand.
    .DESCRIPTION
        Opent '<bestand>.lock' zonder delen toe te laten (FileShare None). Zolang de
        stream open is, kan geen ander proces (ook niet op een ander toestel via een
        gedeelde map) dezelfde lock nemen. Is de lock bezet, dan wordt opnieuw
        geprobeerd tot de timeout uit de configuratie verstreken is.

        DeleteOnClose ruimt het lockbestand op bij Dispose(). Crasht het proces, dan
        geeft het besturingssysteem de handle vrij, zodat er geen verweesde lock blijft.

        De aanroeper moet de teruggegeven stream ALTIJD vrijgeven met Dispose(),
        bij voorkeur in een finally-blok.
    .EXAMPLE
        $lock = Lock-ScoutDataFile -Path $path
        try { <bestand bewerken> } finally { $lock.Dispose() }
    #>
    [CmdletBinding()]
    [OutputType([System.IO.FileStream])]
    param(
        [Parameter(Mandatory)]
        [string]
        $Path,

        [Parameter()]
        [ValidateRange(1, 300)]
        [int]
        $TimeoutSeconds = 10
    )

    $lockPath = "$Path.lock"
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)

    while ($true) {
        try {
            $stream = [System.IO.FileStream]::new(
                $lockPath,
                [System.IO.FileMode]::OpenOrCreate,
                [System.IO.FileAccess]::ReadWrite,
                [System.IO.FileShare]::None,
                1,
                [System.IO.FileOptions]::DeleteOnClose)
            Write-Verbose "Lock genomen op '$lockPath'."
            return $stream
        }
        catch [System.IO.IOException] {
            if ((Get-Date) -ge $deadline) {
                throw (New-ScoutErrorRecord -ErrorId 'DataFileLocked' -Category ResourceBusy -TargetObject $Path -Exception $_.Exception `
                        -Message "Het gegevensbestand '$Path' is al $TimeoutSeconds seconden in gebruik door een ander proces. Probeer later opnieuw.")
            }
            Write-Verbose "Lock op '$lockPath' is bezet, opnieuw proberen."
            Start-Sleep -Milliseconds 200
        }
    }
}
