function New-PFXFromFiles_CLI {
    Param([string]$OpenSSLPath)

    $hOptions = Read-PFXOptions
    if (-not $hOptions) { return }

    try {
        if (Test-Path -LiteralPath $hOptions.OutPFXFile -PathType Container) {
            if (-not $hOptions.FriendlyName) { throw "Enter a friendly name when the output is a folder." }
            $sName = ConvertTo-SafeFileName -Name $hOptions.FriendlyName
            $sFolder = (Get-Item -LiteralPath $hOptions.OutPFXFile -ErrorAction Stop).FullName
            $hOptions.OutPFXFile = Join-Path $sFolder "$sName.pfx"
        }
        if (Test-Path -LiteralPath $hOptions.OutPFXFile) {
            throw "Output file already exists: $($hOptions.OutPFXFile)"
        }
        Merge-OpenSSLPFX @hOptions -OpenSSLPath $OpenSSLPath -ErrorAction Stop
    } catch {
        Write-Host "PFX generation failed: $_" -ForegroundColor Red
        return
    }
    Show-CLIDialogGeneratedFile -Path $hOptions.OutPFXFile -Label "PFX" -DefaultOpenFolder | Out-Null
}
