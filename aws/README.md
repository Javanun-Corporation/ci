# GitHub deploy roles

`github-deploy-role.yaml` is a CloudFormation template that creates the roles GitHub Actions workflows use to deploy one environment. It holds no values: everything comes in as parameters.

## The pattern

Three pieces keep a compromised workflow from taking over the account:

- **`beesure-github-deploy-<Environment>` (the GitHub role).** Workflows assume it through OIDC. It can start CloudFormation deploys, but only ones that name the execution role, and it can pass that one role and nothing else. It has no other IAM permission and no KMS permission. Beyond CloudFormation it can use the SAM artifact bucket and the explorer bucket, create CloudFront invalidations, run Amplify deployments, read `/beesure/<Environment>/*` in SSM, write `/beesure/<Environment>/outputs/*` and `/beesure/<Environment>/deployed/*`, and read secrets under `beesure/<Environment>/*` and `beesure/*/<Environment>/*` (plus any in `ExtraSecretArns`).
- **`beesure-cfn-exec-<Environment>` (the execution role).** Only the CloudFormation service can assume it. It creates the stack resources (Lambda, API Gateway, SQS, SNS, Step Functions, EventBridge rules, logs, alarms, Cognito, S3, CloudFront, SSM, Secrets Manager). It may create IAM roles only when the request attaches the boundary policy, may change other IAM roles only under the `beesure-*` and `fleetbase-*` prefixes, and has an explicit deny on every IAM action against the two deploy roles and the boundary policy, and on removing any permissions boundary. KMS keys can be created only with the request tag `beesure-environment=<Environment>`, and managed, tagged or untagged only when they carry that tag; an explicit deny stops anyone from adding, changing or removing the `beesure-environment` tag on a key that is not of this environment.
- **`beesure-stack-boundary-<Environment>` (the boundary).** Every role a stack creates must carry it. It allows everything except IAM, Organizations, account settings and `sts:AssumeRole`, so a stack role keeps the service access it needs but can never change IAM.

## What the templates and deploy commands must do

- Deploy with `sam deploy --role-arn <CfnExecRoleArn>`. The GitHub role is refused without it.
- Give each template a `PermissionsBoundaryArn` parameter (set from the stack output `BoundaryPolicyArn`) and set `PermissionsBoundary: !Ref PermissionsBoundaryArn` on every `AWS::IAM::Role` it creates, including the roles SAM generates for functions (`Globals: Function: PermissionsBoundary`).
- Tag every `AWS::KMS::Key` with `beesure-environment: <Environment>`.
- The SAM artifact bucket stack `aws-sam-cli-managed-default` must exist before the first deploy (an administrator runs `sam deploy --resolve-s3` once per account and region, or creates the stack by hand), because SAM creates that bucket with the caller's own credentials and the GitHub role cannot create buckets.
- Roles that existed before the boundary was introduced have no boundary. With `RequireBoundaryOnRoleWrites=true` (the default) the execution role may not change their policies or trust, so the first pipeline deploy over such roles (dev's) runs with `RequireBoundaryOnRoleWrites=false`; the deploy then gives the roles the boundary through the template's `PermissionsBoundary` property, and the stack is updated back to `true`.

## Naming rule

Everything an environment's roles may touch is scoped by name, so the environment must be in every name:

- Stacks are `beesure-<component>-<env>` and `fleetbase-<component>-<env>` (for example `beesure-cloud-test`, `fleetbase-webhook-test`). The GitHub role's CloudFormation permissions match `stack/beesure-*-<env>/*` and `stack/fleetbase-*-<env>/*`.
- Resources the stacks name themselves (functions, queues, topics, alarms, rules, log groups, state machines) are `beesure-<component>-<env>-<name>`; SAM names roles and functions `<stack>-<Logical>-<suffix>`, which also fits. IAM role writes match `role/beesure-*-<env>-*` and `role/fleetbase-*-<env>-*`; buckets match `beesure-*-<env>*`.
- Stacks that predate this rule are listed in `LegacyStackNames` (dev passes `fleetbase-webhook-stack`) and are allowed by exact stack name, with their resources and roles matched as `<stack>-*`.

Inside one AWS account, environments are separated by naming only. The boundary allows every non-IAM service action on `*`, so a stack role can still reach another environment's resources if both live in the same account. Separate AWS accounts per environment give real isolation; that decision is pending with the owner.

## Parameters

| Parameter | Meaning |
| --- | --- |
| `Environment` | `dev`, `test` or `live`. Names the roles and policies, the SSM and Secrets Manager paths, and the GitHub Environment allowed to assume the GitHub role. |
| `CreateOidcProvider` | `true` creates the GitHub OIDC provider (`token.actions.githubusercontent.com`, audience `sts.amazonaws.com`). An AWS account has one, so only the first environment deployed in an account uses `true`. |
| `GitHubOrg` | The GitHub organization. Default `Javanun-Corporation`. |
| `Repos` | Comma-separated names of the repositories that send GitHub's name-based subject (`sub` = `repo:<GitHubOrg>/<repo>:environment:<Environment>`), at most 8. Default `javanun`. |
| `GitHubOrgId` | The numeric ID of `GitHubOrg`. Default `227654728`. Used only in the immutable subject; a different `GitHubOrg` needs its own ID. |
| `ImmutableRepos` | Comma-separated `<name>@<numeric repository ID>` of the repositories that send GitHub's immutable subject (`sub` = `repo:<GitHubOrg>@<GitHubOrgId>/<repo>@<repoId>:environment:<Environment>`), at most 8. Default `javanun@1038678368,navigator-app@1192863279,BeeSureDemo@1080763394,beesure-client-app@1468970259`. Repositories created after 2026-07-15, or renamed or transferred after it, send this form; a repository's setting `use_immutable_subject` (`GET /repos/<org>/<repo>/actions/oidc/customization/sub`) says which form it sends. A deleted and re-created repository gets a new ID and must be listed again. |

A workflow can assume the GitHub role only from a repository in `Repos` or in `ImmutableRepos`, in the GitHub Environment named like `Environment`. The role trusts the two lists together: to remove a repository, remove it from both; to add one, put it in the list that matches the form it sends.
| `LegacyStackNames` | Comma-separated names of stacks that predate the naming rule, at most 2. Default empty, which adds nothing. |
| `RequireBoundaryOnRoleWrites` | `true` (default) or `false`. When `true`, `PutRolePolicy`, `AttachRolePolicy`, `DeleteRolePolicy`, `DetachRolePolicy` and `UpdateAssumeRolePolicy` need the role to carry the boundary. `false` is only for the first deploy over roles that predate it. |
| `ExtraSecretArns` | Comma-separated Secrets Manager ARNs the roles may also read, for secrets outside `beesure/` such as a database secret RDS manages. Default empty, which adds nothing. |

Outputs: `RoleArn` (the GitHub role; store it as the `AWS_DEPLOY_ROLE_ARN` variable of the GitHub Environment), `CfnExecRoleArn` and `BoundaryPolicyArn`.

## Deploying it

Run this once per account and environment, with credentials that may create IAM roles and OIDC providers:

```sh
aws cloudformation deploy \
  --template-file aws/github-deploy-role.yaml \
  --stack-name beesure-github-deploy-<environment> \
  --capabilities CAPABILITY_NAMED_IAM \
  --parameter-overrides Environment=<environment> CreateOidcProvider=<true|false>
```

On an existing stack, a parameter that is not passed keeps the stack's current value, so a changed default in this template is not applied. Pass a changed list explicitly, for example `--parameter-overrides Repos=javanun ImmutableRepos=<name>@<id>,...`.

## Scoping

Each service is scoped by name wherever AWS supports it, using the naming rule above; the SAM artifact bucket stack `aws-sam-cli-managed-default` is shared. A change set ARN holds no stack name, so `cloudformation:DescribeChangeSet` by ARN is the one CloudFormation permission that is not scoped to the environment. Where a service has no name-based scoping (API Gateway APIs, Cognito user pools, CloudFront distributions and Amplify apps have generated IDs; list and describe calls take no resource) the statement uses the narrowest resource AWS accepts and says why in a comment. See the naming rule above for how environments are kept apart.
