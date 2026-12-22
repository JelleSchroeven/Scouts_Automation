function Resolve-ScoutBranchName {
    <#
    .SYNOPSIS
        Checks that branches exist and returns their official spelling.
    .DESCRIPTION
        'wouters' becomes 'Wouters' as in the branch list, duplicates are left out.
        If a branch does not exist, an error with error code BranchNotFound follows.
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
                    -Message "The branch '$requested' does not exist. Register it first with New-ScoutBranch.")
        }
        if (-not $resolved.Contains($KnownBranch[$index].Name)) {
            $resolved.Add($KnownBranch[$index].Name)
        }
    }
    # Comma: return the array as a whole, even if it contains one element.
    , $resolved.ToArray()
}
