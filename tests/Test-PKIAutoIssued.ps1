$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\Project_UDF\functions\Requests\New-PKISignedCertAndPFX_CLI.ps1')

$script:Disposition = 3
$script:IssueSuccess = $false
$script:RetrieveSuccess = $true
$script:IssueCalled = $false
$script:RetrieveCalled = $false
$script:PfxCalled = $false

function New-CSR_CLI { [pscustomobject]@{ Folder = 'test'; CSR = @{ KeyPassword = $null }; MoreInfo = @{} } }
function Send-CSRToCA_CLI {
    [pscustomobject]@{
        Result = [pscustomobject]@{ Success = $true; Disposition = $script:Disposition; RequestID = 42 }
        PKIServer = 'ca'
        CAName = 'issuer'
    }
}
function Invoke-IssueCSR_CLI {
    $script:IssueCalled = $true
    [pscustomobject]@{ Success = $script:IssueSuccess; Output = 'resubmit rejected' }
}
function Get-IssuedCertificate_CLI {
    $script:RetrieveCalled = $true
    [pscustomobject]@{ Success = $script:RetrieveSuccess; Output = 'not issued' }
}
function New-PFX_CLI {
    $script:PfxCalled = $true
    [pscustomobject]@{ PfxPath = 'test.pfx' }
}

$cases = @(
    @{ Disposition = 3; IssueSuccess = $false; RetrieveSuccess = $true; ExpectIssue = $false; ExpectPfx = $true }
    @{ Disposition = 5; IssueSuccess = $false; RetrieveSuccess = $true; ExpectIssue = $true; ExpectPfx = $true }
    @{ Disposition = 5; IssueSuccess = $false; RetrieveSuccess = $false; ExpectIssue = $true; ExpectPfx = $false }
)
foreach ($case in $cases) {
    $script:Disposition = $case.Disposition
    $script:IssueSuccess = $case.IssueSuccess
    $script:RetrieveSuccess = $case.RetrieveSuccess
    $script:IssueCalled = $false
    $script:RetrieveCalled = $false
    $script:PfxCalled = $false

    $result = New-PKISignedCertAndPFX_CLI
    if ($script:IssueCalled -ne $case.ExpectIssue -or -not $script:RetrieveCalled -or $script:PfxCalled -ne $case.ExpectPfx) {
        throw "Unexpected PKI flow for disposition $($case.Disposition), retrieval success $($case.RetrieveSuccess)."
    }
    if ($case.ExpectPfx -and -not $result.PfxPath) { throw 'The PFX was not returned after successful certificate retrieval.' }
}

Write-Output 'PKI auto-issued and resubmit-race tests passed.'
