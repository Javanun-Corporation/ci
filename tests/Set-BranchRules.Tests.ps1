#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '..' 'scripts' 'Set-BranchRules.ps1')
}

Describe 'New-BranchRuleset' {
    It 'builds the dev gate with squash and merge' {
        $r = New-BranchRuleset -Branch 'dev' -MergeMethods @('squash', 'merge')
        $r.name | Should -Be 'dev-gate'
        $r.target | Should -Be 'branch'
        $r.enforcement | Should -Be 'active'
        $r.bypass_actors.Count | Should -Be 0
        $r.conditions.ref_name.include | Should -Be @('refs/heads/dev')
        $r.conditions.ref_name.exclude.Count | Should -Be 0
        $pr = $r.rules | Where-Object { $_.type -eq 'pull_request' }
        ($pr.parameters.allowed_merge_methods -join ',') | Should -Be 'squash,merge'
        $checks = ($r.rules | Where-Object { $_.type -eq 'required_status_checks' }).parameters.required_status_checks
        (($checks | ForEach-Object { $_.context }) -join ',') | Should -Be 'ci,branch-policy'
    }

    It 'lets live allow only merge' {
        $r = New-BranchRuleset -Branch 'live' -MergeMethods @('merge')
        $r.name | Should -Be 'live-gate'
        $pr = $r.rules | Where-Object { $_.type -eq 'pull_request' }
        ($pr.parameters.allowed_merge_methods -join ',') | Should -Be 'merge'
    }

    It 'has exactly the four rule types in order' {
        $r = New-BranchRuleset -Branch 'dev' -MergeMethods @('merge')
        (($r.rules | ForEach-Object { $_.type }) -join ',') | Should -Be 'deletion,non_fast_forward,pull_request,required_status_checks'
    }

    It 'requires no approvals and sets the pull request flags off' {
        $r = New-BranchRuleset -Branch 'dev' -MergeMethods @('merge')
        $p = ($r.rules | Where-Object { $_.type -eq 'pull_request' }).parameters
        $p.required_approving_review_count | Should -Be 0
        $p.dismiss_stale_reviews_on_push | Should -BeFalse
        $p.require_code_owner_review | Should -BeFalse
        $p.require_last_push_approval | Should -BeFalse
        $p.required_review_thread_resolution | Should -BeFalse
        ($r.rules | Where-Object { $_.type -eq 'required_status_checks' }).parameters.strict_required_status_checks_policy | Should -BeFalse
    }

    It 'takes the required checks as a parameter' {
        $r = New-BranchRuleset -Branch 'main' -MergeMethods @('merge') -RequiredChecks @('only')
        $checks = ($r.rules | Where-Object { $_.type -eq 'required_status_checks' }).parameters.required_status_checks
        @($checks).Count | Should -Be 1
        @($checks)[0].context | Should -Be 'only'
    }

    It 'serialises single-element lists as JSON arrays' {
        $json = New-BranchRuleset -Branch 'live' -MergeMethods @('merge') -RequiredChecks @('ci') | ConvertTo-Json -Depth 10
        $json | Should -Match '"allowed_merge_methods":\s*\['
        $json | Should -Match '"include":\s*\['
    }
}

Describe 'Set-BranchRules' {
    BeforeEach {
        Mock Invoke-GhApi { @(@{ id = 7; name = 'dev-gate' }) } -ParameterFilter { $Method -eq 'GET' }
        Mock Invoke-GhApi { @{ id = 99 } } -ParameterFilter { $Method -ne 'GET' }
    }

    It 'updates an existing ruleset and creates a missing one' {
        Set-BranchRules -Repo 'o/r' -Branches 'dev', 'test'
        Should -Invoke Invoke-GhApi -Times 1 -Exactly -ParameterFilter { $Method -eq 'GET' -and $Path -eq 'repos/o/r/rulesets' }
        Should -Invoke Invoke-GhApi -Times 1 -Exactly -ParameterFilter { $Method -eq 'PUT' -and $Path -eq 'repos/o/r/rulesets/7' }
        Should -Invoke Invoke-GhApi -Times 1 -Exactly -ParameterFilter { $Method -eq 'POST' -and $Path -eq 'repos/o/r/rulesets' }
    }

    It 'gives the integration branch squash and merge and the others merge only' {
        Set-BranchRules -Repo 'o/r' -Branches 'dev', 'test'
        Should -Invoke Invoke-GhApi -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'PUT' -and (($Body.rules | Where-Object { $_.type -eq 'pull_request' }).parameters.allowed_merge_methods -join ',') -eq 'squash,merge'
        }
        Should -Invoke Invoke-GhApi -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'POST' -and $Body.name -eq 'test-gate' -and (($Body.rules | Where-Object { $_.type -eq 'pull_request' }).parameters.allowed_merge_methods -join ',') -eq 'merge'
        }
    }

    It 'makes no PUT or POST call with -WhatIf' {
        Set-BranchRules -Repo 'o/r' -Branches 'dev', 'test' -WhatIf
        Should -Invoke Invoke-GhApi -Times 0 -Exactly -ParameterFilter { $Method -eq 'PUT' -or $Method -eq 'POST' }
    }
}
