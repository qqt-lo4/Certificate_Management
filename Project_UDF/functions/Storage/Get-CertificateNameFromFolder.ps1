function Get-CertificateNameFromFolder {
    Param(
        [Parameter(Mandatory, Position = 0)]
        [string]$FolderName
    )
    $sRegex = "^(?<dns>$(Get-DNSRegex -NoBoundary))_[0-9]{4,4}(0[1-9]|1[0-2])(0[1-9]|1[0-9]|2[0-9]|30|31)-((0|1)[0-9]|2[0-3])[0-5][0-9][0-5][0-9]$"
    $ss = Select-String -InputObject $FolderName -Pattern $sRegex -AllMatches
    if ($ss) {
        return ($ss.Matches.Groups | Where-Object { $_.Name -eq "dns" }).Value
    } else {
        return $FolderName
    }
}
