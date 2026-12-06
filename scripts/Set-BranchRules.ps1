<#
.SYNOPSIS
Creates or updates the branch rulesets (one "<branch>-gate" per branch) on a GitHub repository.

.EXAMPLE
pwsh scripts/Set-BranchRules.ps1 -Repo Javanun-Corporation/javanun -Branches dev,test,live -WhatIf

Dot-source the file to use the functions without running anything.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$Repo,
    [string[]]$Branches
)

function Invoke-GhApi {
    param(
        [Parameter(Mandatory)][string]$Method,
        [Parameter(Mandatory)][string]$Path,
        [hashtable]$Body
    )
    if ($Body) {
        $json = $Body | ConvertTo-Json -Depth 10
        $raw = $json | gh api --method $Method $Path --input - | Out-String
    }
    else {
        $raw = gh api --method $Method $Path | Out-String
    }
    if ($LASTEXITCODE -ne 0) { throw "gh api $Method $Path failed with exit code $LASTEXITCODE" }
    if ([string]::IsNullOrWhiteSpace($raw)) { return $null }
    return $raw | ConvertFrom-Json
}

function New-BranchRuleset {
    param(
        [Parameter(Mandatory)][string]$Branch,
        [Parameter(Mandatory)][string[]]$MergeMethods,
        [string[]]$RequiredChecks = @('ci', 'branch-policy')
    )
    return @{
        name          = "$Branch-gate"
        target        = 'branch'
        enforcement   = 'active'
        bypass_actors = @()
        conditions    = @{
            ref_name = @{
                include = @("refs/heads/$Branch")
                exclude = @()
            }
        }
        rules         = @(
            @{ type = 'deletion' }
            @{ type = 'non_fast_forward' }
            @{
                type       = 'pull_request'
                parameters = @{
                    required_approving_review_count   = 0
                    dismiss_stale_reviews_on_push     = $false
                    require_code_owner_review         = $false
                    require_last_push_approval        = $false
                    required_review_thread_resolution = $false
                    allowed_merge_methods             = @($MergeMethods)
                }
            }
            @{
                type       = 'required_status_checks'
                parameters = @{
                    strict_required_status_checks_policy = $false
                    required_status_checks               = @($RequiredChecks | ForEach-Object { @{ context = $_ } })
                }
            }
        )
    }
}

function Set-BranchRules {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$Repo,
        [Parameter(Mandatory)][string[]]$Branches
    )
    $existing = @(Invoke-GhApi -Method GET -Path "repos/$Repo/rulesets")
    # The first branch is the integration branch and also allows squash.
    for ($i = 0; $i -lt $Branches.Count; $i++) {
        $branch = $Branches[$i]
        $methods = if ($i -eq 0) { @('squash', 'merge') } else { @('merge') }
        $body = New-BranchRuleset -Branch $branch -MergeMethods $methods
        $current = $existing | Where-Object { $_.name -eq $body.name } | Select-Object -First 1
        if ($current) {
            if ($PSCmdlet.ShouldProcess("$Repo ruleset $($body.name)", 'Update')) {
                Invoke-GhApi -Method PUT -Path "repos/$Repo/rulesets/$($current.id)" -Body $body | Out-Null
            }
        }
        elseif ($PSCmdlet.ShouldProcess("$Repo ruleset $($body.name)", 'Create')) {
            Invoke-GhApi -Method POST -Path "repos/$Repo/rulesets" -Body $body | Out-Null
        }
    }
}

if ($Repo -and $Branches) {
    Set-BranchRules -Repo $Repo -Branches $Branches
}
