function ConvertFrom-CryptoCurveOid {
    <#
    .SYNOPSIS
        Returns the curve name of a named-curve OID (internal).

    .PARAMETER Oid
        Dotted OID.

    .OUTPUTS
        System.String (nistp256, nistp384, nistp521).

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param([string]$Oid)
    switch ($Oid) {
        "1.2.840.10045.3.1.7" { return "nistp256" }
        "1.3.132.0.34"        { return "nistp384" }
        "1.3.132.0.35"        { return "nistp521" }
    }
    throw "Unsupported elliptic curve (OID $Oid)."
}
