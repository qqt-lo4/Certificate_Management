function Get-CryptoDerChildren {
    <#
    .SYNOPSIS
        Returns the elements inside a constructed DER element (SEQUENCE, SET, context tag).

    .PARAMETER Element
        A constructed element (Read-CryptoDerElement).

    .OUTPUTS
        PSCustomObject[] (see Read-CryptoDerElement).

    .EXAMPLE
        $aFields = Get-CryptoDerChildren (Read-CryptoDerElement $aDer)

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [object]$Element
    )
    $aChildren = New-Object System.Collections.Generic.List[object]
    $iPos = $Element.ValueOffset
    while ($iPos -lt $Element.End) {
        $oChild = Read-CryptoDerElement -Bytes $Element.Bytes -Offset $iPos
        $aChildren.Add($oChild)
        $iPos = $oChild.End
    }
    return ,$aChildren.ToArray()
}
