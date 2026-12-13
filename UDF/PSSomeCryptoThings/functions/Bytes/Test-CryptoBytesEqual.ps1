function Test-CryptoBytesEqual {
    <#
    .SYNOPSIS
        Compares two byte arrays in constant time.

    .DESCRIPTION
        The time taken does not depend on where the arrays differ, so the comparison of a MAC or a
        signature does not leak information.

    .PARAMETER ReferenceBytes
        First array.

    .PARAMETER DifferenceBytes
        Second array.

    .OUTPUTS
        System.Boolean

    .EXAMPLE
        Test-CryptoBytesEqual $aExpectedMac $aReceivedMac

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [AllowEmptyCollection()]
        [AllowNull()]
        [byte[]]$ReferenceBytes,
        [Parameter(Mandatory, Position = 1)]
        [AllowEmptyCollection()]
        [AllowNull()]
        [byte[]]$DifferenceBytes
    )
    if ($null -eq $ReferenceBytes -or $null -eq $DifferenceBytes) { return $false }
    if ($ReferenceBytes.Length -ne $DifferenceBytes.Length) { return $false }
    $iDiff = 0
    for ($i = 0; $i -lt $ReferenceBytes.Length; $i++) { $iDiff = $iDiff -bor ($ReferenceBytes[$i] -bxor $DifferenceBytes[$i]) }
    return ($iDiff -eq 0)
}
