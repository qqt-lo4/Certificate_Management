function Get-CryptoDerValue {
    <#
    .SYNOPSIS
        Returns the value bytes of a DER element, or its value as an integer / OID.

    .PARAMETER Element
        The element (Read-CryptoDerElement).

    .PARAMETER AsInteger
        Return a BigInteger (INTEGER, two's complement).

    .PARAMETER AsOid
        Return a dotted OID string (OBJECT IDENTIFIER).

    .OUTPUTS
        System.Byte[], System.Numerics.BigInteger or System.String.

    .EXAMPLE
        Get-CryptoDerValue $aFields[1] -AsInteger

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [object]$Element,
        [switch]$AsInteger,
        [switch]$AsOid
    )
    $aValue = Get-CryptoSubBytes $Element.Bytes $Element.ValueOffset $Element.Length
    if ($AsInteger) {
        if ($aValue.Length -eq 0) { return [bigint]::Zero }
        [Array]::Reverse($aValue)
        return (New-Object System.Numerics.BigInteger (,$aValue))
    }
    if ($AsOid) {
        $aParts = New-Object System.Collections.Generic.List[string]
        $iFirst = [int]$aValue[0]
        $aParts.Add([string][Math]::Min(2, [Math]::Floor($iFirst / 40)))
        $aParts.Add([string]($iFirst - 40 * [Math]::Min(2, [Math]::Floor($iFirst / 40))))
        $oValue = [bigint]::Zero
        for ($i = 1; $i -lt $aValue.Length; $i++) {
            $oValue = ($oValue -shl 7) + ($aValue[$i] -band 0x7F)
            if (($aValue[$i] -band 0x80) -eq 0) { $aParts.Add($oValue.ToString()); $oValue = [bigint]::Zero }
        }
        return ($aParts -join ".")
    }
    return ,$aValue
}
