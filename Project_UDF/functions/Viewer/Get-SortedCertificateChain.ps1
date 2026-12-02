function Get-SortedCertificateChain {
    # Orders a set of certificates from the leaf to the root. Duplicates are removed and the
    # certificates that are not part of the leaf's chain are appended at the end.
    Param(
        [System.Security.Cryptography.X509Certificates.X509Certificate2[]]$Certificates
    )
    $aCerts = @($Certificates | Where-Object { $_ } | Sort-Object -Property Thumbprint -Unique)
    if ($aCerts.Count -le 1) { return $aCerts }
    $aLeaves = @($aCerts | Where-Object {
        $oCandidate = $_
        -not ($aCerts | Where-Object { Test-CertificateIsParent -Parent $oCandidate -Child $_ })
    })
    $aOrdered = @()
    $oCurrent = if ($aLeaves.Count -gt 0) { $aLeaves[0] } else { $aCerts[0] }
    while ($oCurrent -and ($aOrdered.Count -eq 0 -or $aOrdered.Thumbprint -notcontains $oCurrent.Thumbprint)) {
        $aOrdered += $oCurrent
        $oChild = $oCurrent
        $oCurrent = $aCerts | Where-Object { Test-CertificateIsParent -Parent $_ -Child $oChild } | Select-Object -First 1
    }
    $aOrdered += @($aCerts | Where-Object { $aOrdered.Thumbprint -notcontains $_.Thumbprint })
    return $aOrdered
}
