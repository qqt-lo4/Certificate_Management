function ConvertTo-CertFormValues {
    # Builds the wizard initial values (certificate object + SAN) from an existing certificate
    Param(
        [Parameter(Mandatory)]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$Certificate
    )
    $oCert = $Certificate
    $hDN = ConvertFrom-X500DistinguishedName -DistinguishedName $oCert.Subject
    $hCertObj = [ordered]@{
        CommonName         = if ($hDN.Contains("CN")) { $hDN.CN } else { "" }
        Organisation       = if ($hDN.Contains("O"))  { $hDN.O }  else { "" }
        OrganisationalUnit = if ($hDN.Contains("OU")) { $hDN.OU } else { "" }
        Locality           = if ($hDN.Contains("L"))  { $hDN.L }  else { "" }
        State              = if ($hDN.Contains("S"))  { $hDN.S }  elseif ($hDN.Contains("ST")) { $hDN.ST } else { "" }
        CountryCode        = if ($hDN.Contains("C"))  { $hDN.C }  else { "" }
    }

    $hSANByType = Get-CertificateSAN -Certificate $oCert
    $hSAN = @{}
    if ($hSANByType.Contains("DNS_NAME") -and $hSANByType.DNS_NAME.Count -gt 0) {
        $hSAN.SANdns = @($hSANByType.DNS_NAME)
    }
    if ($hSANByType.Contains("IP_ADDRESS") -and $hSANByType.IP_ADDRESS.Count -gt 0) {
        $hSAN.SANipaddress = @($hSANByType.IP_ADDRESS)
    }

    return @{
        CertAndSAN = @{
            CertificateObject = $hCertObj
            SAN = $hSAN
        }
    }
}
