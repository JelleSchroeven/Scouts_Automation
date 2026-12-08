function Resolve-ScoutBranchName {
    <#
    .SYNOPSIS
        Controleert dat takken bestaan en geeft hun officiële schrijfwijze terug.
    .DESCRIPTION
        'wouters' wordt 'Wouters' zoals in de takkenlijst, dubbels worden weggelaten.
        Bestaat een tak niet, dan volgt een fout met de foutcode BranchNotFound.
    .EXAMPLE
        Resolve-ScoutBranchName -Name 'wouters', 'Jonggivers' -KnownBranch $branches
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [string[]]
        $Name,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]
        $KnownBranch
    )

    $resolved = [System.Collections.Generic.List[string]]::new()
    foreach ($requested in $Name) {
        $index = Get-ScoutRecordIndex -List $KnownBranch -KeyProperty 'Name' -Key $requested.Trim()
        if ($index -lt 0) {
            throw (New-ScoutErrorRecord -ErrorId 'BranchNotFound' -Category ObjectNotFound -TargetObject $requested `
                    -Message "De tak '$requested' bestaat niet. Registreer ze eerst met New-ScoutBranch.")
        }
        if (-not $resolved.Contains($KnownBranch[$index].Name)) {
            $resolved.Add($KnownBranch[$index].Name)
        }
    }
    # Komma: geef de array als één geheel terug, ook als ze één element bevat.
    , $resolved.ToArray()
}
