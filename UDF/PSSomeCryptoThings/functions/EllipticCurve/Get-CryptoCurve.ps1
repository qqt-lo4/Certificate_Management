function Get-CryptoCurve {
    <#
    .SYNOPSIS
        Returns the parameters of a NIST prime curve (P-256, P-384, P-521).

    .DESCRIPTION
        Accepted names: nistp256 / P-256 / secp256r1, nistp384 / P-384 / secp384r1,
        nistp521 / P-521 / secp521r1. The three curves have a = -3. The object also gives the hash
        that goes with the curve in SSH and in ECDSA signatures (SHA-256 / SHA-384 / SHA-512).

    .PARAMETER Name
        Curve name.

    .OUTPUTS
        PSCustomObject: Name, P, A, B, Gx, Gy, N, Size (bytes of a coordinate), Hash.

    .EXAMPLE
        (Get-CryptoCurve nistp256).N

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Name
    )
    if ($null -eq $script:CryptoCurves) {
        $oStyle = [System.Globalization.NumberStyles]::AllowHexSpecifier
        $aDefinitions = @(
            @{ Name = "nistp256"; Size = 32; Hash = "SHA256"
               P  = "FFFFFFFF00000001000000000000000000000000FFFFFFFFFFFFFFFFFFFFFFFF"
               B  = "5AC635D8AA3A93E7B3EBBD55769886BC651D06B0CC53B0F63BCE3C3E27D2604B"
               Gx = "6B17D1F2E12C4247F8BCE6E563A440F277037D812DEB33A0F4A13945D898C296"
               Gy = "4FE342E2FE1A7F9B8EE7EB4A7C0F9E162BCE33576B315ECECBB6406837BF51F5"
               N  = "FFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551" }
            @{ Name = "nistp384"; Size = 48; Hash = "SHA384"
               P  = "FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFFFF0000000000000000FFFFFFFF"
               B  = "B3312FA7E23EE7E4988E056BE3F82D19181D9C6EFE8141120314088F5013875AC656398D8A2ED19D2A85C8EDD3EC2AEF"
               Gx = "AA87CA22BE8B05378EB1C71EF320AD746E1D3B628BA79B9859F741E082542A385502F25DBF55296C3A545E3872760AB7"
               Gy = "3617DE4A96262C6F5D9E98BF9292DC29F8F41DBD289A147CE9DA3113B5F0B8C00A60B1CE1D7E819D7A431D7C90EA0E5F"
               N  = "FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFC7634D81F4372DDF581A0DB248B0A77AECEC196ACCC52973" }
            @{ Name = "nistp521"; Size = 66; Hash = "SHA512"
               P  = "01FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF"
               B  = "0051953EB9618E1C9A1F929A21A0B68540EEA2DA725B99B315F3B8B489918EF109E156193951EC7E937B1652C0BD3BB1BF073573DF883D2C34F1EF451FD46B503F00"
               Gx = "00C6858E06B70404E9CD9E3ECB662395B4429C648139053FB521F828AF606B4D3DBAA14B5E77EFE75928FE1DC127A2FFA8DE3348B3C1856A429BF97E7E31C2E5BD66"
               Gy = "011839296A789A3BC0045C8A5FB42C7D1BD998F54449579B446817AFBD17273E662C97EE72995EF42640C550B9013FAD0761353C7086A272C24088BE94769FD16650"
               N  = "01FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFA51868783BF2F966B7FCC0148F709A5D03BB5C9B8899C47AEBB6FB71E91386409" }
        )
        $script:CryptoCurves = @{}
        foreach ($hDef in $aDefinitions) {
            $oP = [bigint]::Parse("0" + $hDef.P, $oStyle)
            $script:CryptoCurves[$hDef.Name] = [pscustomobject]@{
                PSTypeName = "PSSomeCryptoThings.Curve"
                Name = $hDef.Name
                P    = $oP
                A    = $oP - 3
                B    = [bigint]::Parse("0" + $hDef.B, $oStyle)
                Gx   = [bigint]::Parse("0" + $hDef.Gx, $oStyle)
                Gy   = [bigint]::Parse("0" + $hDef.Gy, $oStyle)
                N    = [bigint]::Parse("0" + $hDef.N, $oStyle)
                Size = $hDef.Size
                Hash = $hDef.Hash
            }
        }
    }
    $sKey = switch -Regex ($Name.ToLowerInvariant()) {
        '^(nistp256|p-?256|secp256r1|prime256v1)$' { "nistp256" }
        '^(nistp384|p-?384|secp384r1)$'            { "nistp384" }
        '^(nistp521|p-?521|secp521r1)$'            { "nistp521" }
        default { throw "Get-CryptoCurve : unsupported curve '$Name' (nistp256, nistp384 or nistp521)." }
    }
    return $script:CryptoCurves[$sKey]
}
