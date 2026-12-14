# Load all .ps1 functions from the functions directory and its subdirectories (not the tests)
foreach ($Script in (Get-ChildItem -Path (Join-Path $PSScriptRoot 'functions') -Filter '*.ps1' -File -Recurse -FollowSymlink)) {
    try {
        . $Script.FullName
    } catch {
        Write-Error "Failed to load $($Script.FullName): $_"
    }
}
