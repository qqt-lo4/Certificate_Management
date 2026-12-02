function Connect-PKIServer {
    [CmdletBinding()]
    Param(
        [Parameter(Mandatory)]
        [string]$PKIServer
    )
    $oResult = Connect-CLIDialogPSSession -ComputerName $PKIServer -Credential $Global:PKICredential -Session $Global:PKISession -Message "Please provide credentials to connect to" -AllowCancel
    if ($oResult -and $oResult.PSTypeNames[0] -notlike "DialogResult.Action.*") {
        $Global:PKICredential = $oResult.Credential
        $Global:PKISession = $oResult.Session
        return $true
    }
    return $false
}
