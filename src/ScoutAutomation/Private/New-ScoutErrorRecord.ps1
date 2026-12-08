function New-ScoutErrorRecord {
    <#
    .SYNOPSIS
        Maakt een ErrorRecord met een vaste foutcode en categorie.
    .DESCRIPTION
        Publieke functies geven fouten door via $PSCmdlet.WriteError (niet-blokkerend)
        of $PSCmdlet.ThrowTerminatingError (blokkerend). Beide verwachten een ErrorRecord.
        Met een vaste ErrorId kunnen scripts en Pester-tests op een specifieke fout reageren.
    .EXAMPLE
        $record = New-ScoutErrorRecord -Message 'Artikel bestaat al.' -ErrorId 'ItemAlreadyExists' -Category ResourceExists -TargetObject 'Schild'
        $PSCmdlet.WriteError($record)
    #>
    # 'New' maakt hier enkel een object in het geheugen aan, er verandert niets aan het systeem.
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'Maakt enkel een ErrorRecord-object in het geheugen aan.')]
    [CmdletBinding()]
    [OutputType([System.Management.Automation.ErrorRecord])]
    param(
        [Parameter(Mandatory)]
        [string]
        $Message,

        [Parameter(Mandatory)]
        [string]
        $ErrorId,

        [Parameter(Mandatory)]
        [System.Management.Automation.ErrorCategory]
        $Category,

        [Parameter()]
        [object]
        $TargetObject,

        # Oorspronkelijke uitzondering, zodat de details niet verloren gaan.
        [Parameter()]
        [System.Exception]
        $Exception
    )

    if ($Exception) {
        $wrapped = [System.InvalidOperationException]::new($Message, $Exception)
    }
    else {
        $wrapped = [System.InvalidOperationException]::new($Message)
    }

    [System.Management.Automation.ErrorRecord]::new($wrapped, $ErrorId, $Category, $TargetObject)
}
