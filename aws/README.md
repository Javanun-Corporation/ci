# GitHub deploy roles

`github-deploy-role.yaml` is a CloudFormation template that creates the roles GitHub Actions workflows use to deploy one environment. It holds no values: everything comes in as parameters.

## The pattern

Three pieces keep a compromised workflow from taking over the account:

- **`beesure-github-deploy-<Environment>` (the GitHub role).** Workflows assume it through OIDC. It can start CloudFormation deploys, but only ones that name the execution role, and it can pass that one role and nothing else. It has no other IAM permission and no KMS permission. Beyond CloudFormation it can use the SAM artifact bucket and the explorer bucket, create CloudFront invalidations, run Amplify deployments, read `/beesure/<Environment>/*` in SSM, write `/beesure/<Environment>/outputs/*` and `/beesure/<Environment>/deployed/*`, and read secrets under `beesure/<Environment>/*` and `beesure/*/<Environment>/*` (plus any in `ExtraSecretArns`).
- **`beesure-cfn-exec-<Environment>` (the execution role).** Only the CloudFormation service can assume it. It creates the stack resources (Lambda, API Gateway, SQS, SNS, Step Functions, EventBridge rules, logs, alarms, Cognito, S3, CloudFront, SSM, Secrets Manager). It may create IAM roles only when the request attaches the boundary policy, may change other IAM roles only under the `beesure-*` and `fleetbase-*` prefixes, and has an explicit deny on every IAM action against the two deploy roles and the boundary policy, and on removing any permissions boundary. KMS keys can be created only with the request tag `beesure-environment=<Environment>` and managed only when they carry that tag.
- **`beesure-stack-boundary-<Environment>` (the boundary).** Every role a stack creates must carry it. It allows everything except IAM, Organizations, account settings and `sts:AssumeRole`, so a stack role keeps the service access it needs but can never change IAM.

## What the templates and deploy commands must do

- Deploy with `sam deploy --role-arn <CfnExecRoleArn>`. The GitHub role is refused without it.
- Give each template a `PermissionsBoundaryArn` parameter (set from the stack output `BoundaryPolicyArn`) and set `PermissionsBoundary: !Ref PermissionsBoundaryArn` on every `AWS::IAM::Role` it creates, including the roles SAM generates for functions (`Globals: Function: PermissionsBoundary`).
- Tag every `AWS::KMS::Key` with `beesure-environment: <Environment>`.
- The SAM artifact bucket stack `aws-sam-cli-managed-default` must exist before the first deploy (an administrator runs `sam deploy --resolve-s3` once per account and region, or creates the stack by hand), because SAM creates that bucket with the caller's own credentials and the GitHub role cannot create buckets.
- Roles that existed before the boundary was introduced have no boundary; add it the first time a deploy touches them.

## Parameters

| Parameter | Meaning |
| --- | --- |
| `Environment` | `dev`, `test` or `live`. Names the roles and policies, the SSM and Secrets Manager paths, and the GitHub Environment allowed to assume the GitHub role. |
| `CreateOidcProvider` | `true` creates the GitHub OIDC provider (`token.actions.githubusercontent.com`, audience `sts.amazonaws.com`). An AWS account has one, so only the first environment deployed in an account uses `true`. |
| `GitHubOrg` | The GitHub organization. Default `Javanun-Corporation`. |
| `Repos` | Comma-separated repository names, at most 8. Default `javanun,navigator-app,BeeSureDemo,beesure-client-app`. A workflow can assume the GitHub role only from one of these repositories, in the GitHub Environment named like `Environment` (`sub` = `repo:<GitHubOrg>/<repo>:environment:<Environment>`). |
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

## Scoping

Each service is scoped by name prefix wherever AWS supports it: `beesure-*` and `fleetbase-*` for stacks, functions, queues, topics, alarms, rules and log groups, `aws-sam-cli-managed-default` for the SAM artifact bucket stack, and `beesure-*` / `fleetbase-*` for the IAM roles stacks create. Where a service has no name-based scoping (API Gateway APIs, Cognito user pools, CloudFront distributions and Amplify apps have generated IDs; list and describe calls take no resource) the statement uses the narrowest resource AWS accepts and says why in a comment. The prefixes carry no environment, so one account holding two environments would share them; give each environment its own account or its own stack name prefix.
