function New-ScoutErrorRecord {
    <#
    .SYNOPSIS
        Creates an ErrorRecord with a fixed error code and category.
    .DESCRIPTION
        Public functions report errors through $PSCmdlet.WriteError (non-terminating) or
        $PSCmdlet.ThrowTerminatingError (terminating). Both expect an ErrorRecord. With a
        fixed ErrorId, scripts and Pester tests can respond to a specific error.
    .EXAMPLE
        $record = New-ScoutErrorRecord -Message 'Item already exists.' -ErrorId 'ItemAlreadyExists' -Category ResourceExists -TargetObject 'Schild'
        $PSCmdlet.WriteError($record)
    #>
    # 'New' only creates an object in memory here, nothing on the system changes.
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'Only creates an ErrorRecord object in memory.')]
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

        # Original exception, so its details are not lost.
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
