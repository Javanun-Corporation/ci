# ci

Shared CI pieces for the Javanun-Corporation repositories: a branch-policy action, an AI review workflow, and a script that sets branch rulesets. This repository is public, so nothing in it may hold a value: only YAML, scripts and prompts. Keys and settings live in organization secrets and variables.

## Pieces

- `actions/branch-policy` is a composite action that checks a pull request's source branch. A pull request into the integration branch must come from `<prefix>/...` (default prefixes `feature` and `bugfix`). A pull request into another branch of the chain must come from the branch right before it. A pull request into any other branch passes with a message. The script is `scripts/branch-policy.sh`.
- `.github/workflows/ai-review.yml` is a reusable workflow that reviews a pull request with Claude or Codex and leaves comments only: it never approves or requests changes. `scripts/review-gate.sh` decides whether it runs, and `prompts/review.md` is the prompt.
- `scripts/Set-BranchRules.ps1` creates or updates one `<branch>-gate` ruleset per protected branch: pull request required, no approvals needed, no force push, no deletion, no bypass actors, and the required checks `ci` and `branch-policy`. The first branch listed also allows squash merges; the others allow merge commits only.

## Required checks

Every protected branch requires exactly two status checks: `ci` and `branch-policy`.

## How a repository calls them

Pin the `v1` tag, which is a moving major tag.

`.github/workflows/branch-policy.yml`:

```yaml
name: branch-policy
on:
  pull_request:
    types: [opened, edited, reopened, synchronize]
jobs:
  branch-policy:
    runs-on: ubuntu-latest
    steps:
      - uses: Javanun-Corporation/ci/actions/branch-policy@v1
        with:
          integration: dev
```

`.github/workflows/ai-review.yml`:

```yaml
name: ai-review
on:
  pull_request:
    types: [opened, synchronize, reopened, ready_for_review]
permissions:
  contents: read
  pull-requests: write
  issues: write
  id-token: write
jobs:
  review:
    uses: Javanun-Corporation/ci/.github/workflows/ai-review.yml@v1
    secrets: inherit
```

A repository whose integration branch is `main` passes `integration: main` and `chain: main` to the action.

## AI review settings

The organization variable `AI_REVIEW_AGENT` picks the reviewer:

- `claude` reviews with `anthropics/claude-code-action@v1` and needs the organization secret `ANTHROPIC_API_KEY`. That action also needs the Claude GitHub App (https://github.com/apps/claude) installed on the repository.
- `codex` reviews with `openai/codex-action@v1` and needs the organization secret `OPENAI_API_KEY`.
- `off`, or unset, skips the review.

The review also skips drafts, pull requests from forks, and promotion pull requests (`dev` into `test`, `test` into `live`). An unknown value, or an agent whose key is missing, skips with a warning and never fails the pull request.

## Moving the v1 tag

After a change is merged and the repo owner agrees, move the tag with `git tag -f v1 && git push -f origin v1`. Never move it without that yes.

## Tests

`bash tests/branch-policy.test.sh`, `bash tests/review-gate.test.sh`, and `Invoke-Pester tests/Set-BranchRules.Tests.ps1` (Pester 5). The `self-test` workflow runs them with shellcheck and actionlint on every pull request, and runs the branch-policy check against this repository with `integration: main`.
