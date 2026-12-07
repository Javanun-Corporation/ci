# GitHub deploy role

`github-deploy-role.yaml` is a CloudFormation template that creates the role GitHub Actions workflows assume through OIDC to deploy one environment. It holds no values: everything comes in as parameters.

## What it creates

- The GitHub OIDC provider (`token.actions.githubusercontent.com`, audience `sts.amazonaws.com`), only when `CreateOidcProvider` is `true`. An AWS account has one such provider, so only the first environment deployed in an account creates it.
- The role `beesure-github-deploy-<Environment>`. A workflow can assume it only when it runs in one of the listed repositories and in the GitHub Environment named like the environment (`sub` = `repo:<GitHubOrg>/<repo>:environment:<Environment>`).
- Three managed policies attached to the role (`-platform`, `-compute` and `-access`, because IAM limits one managed policy to 6,144 characters).

## Parameters

| Parameter | Meaning |
| --- | --- |
| `Environment` | `dev`, `test` or `live`. Names the role, the SSM and Secrets Manager paths it may use, and the GitHub Environment allowed to assume it. |
| `CreateOidcProvider` | `true` or `false`, as above. |
| `GitHubOrg` | The GitHub organization. Default `Javanun-Corporation`. |
| `Repos` | Comma-separated repository names, at most 8. Default `javanun,navigator-app,BeeSureDemo,beesure-client-app`. |

The output `RoleArn` is the value for the `AWS_DEPLOY_ROLE_ARN` variable of the GitHub Environment.

## Deploying it

Run this once per account and environment, with credentials that may create IAM roles and OIDC providers:

```sh
aws cloudformation deploy \
  --template-file aws/github-deploy-role.yaml \
  --stack-name beesure-github-deploy-<environment> \
  --capabilities CAPABILITY_NAMED_IAM \
  --parameter-overrides Environment=<environment> CreateOidcProvider=<true|false>
```

## What the role may do

Each service is scoped by name prefix wherever AWS supports it. The prefixes are `beesure-*` and `fleetbase-*` (stacks, functions, queues, topics, alarms, log groups, state machines), `aws-sam-cli-managed-default` (the SAM artifact bucket stack) and `beesure-*` / `fleetbase-webhook-stack-*` (IAM roles the stacks create). SSM and Secrets Manager use the `Environment` parameter: read `/beesure/<Environment>/*` and `/Fleetbase/*`, write `/beesure/<Environment>/outputs/*` and `/beesure/<Environment>/deployed/*`, and manage secrets named `beesure/*`.

Where a service has no name-based scoping (API Gateway APIs, Cognito user pools, KMS keys, CloudFront distributions and Amplify apps have generated IDs; list and create calls take no resource), the statement uses the narrowest resource AWS accepts and says why in a comment.

Two guards limit privilege escalation through the IAM statements: `iam:AttachRolePolicy` only accepts AWS service-role managed policies, and `iam:PassRole` only passes roles to Lambda, Step Functions and API Gateway.
