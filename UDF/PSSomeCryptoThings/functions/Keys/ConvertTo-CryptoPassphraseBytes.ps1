function ConvertTo-CryptoPassphraseBytes {
    <#
    .SYNOPSIS
        Converts a passphrase (SecureString or string) to UTF-8 bytes (internal).

    .PARAMETER Passphrase
        SecureString, string or $null.

    .OUTPUTS
        System.Byte[] or $null.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param($Passphrase)
    if ($null -eq $Passphrase) { return $null }
    $sPlain = if ($Passphrase -is [System.Security.SecureString]) {
        [System.Net.NetworkCredential]::new("", $Passphrase).Password
    } else {
        [string]$Passphrase
    }
    return ,([System.Text.Encoding]::UTF8.GetBytes($sPlain))
}
