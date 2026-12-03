# ecs-fargate-starter

Terraform modules and a GitHub Actions deploy pipeline for a small web backend on AWS (ECS Fargate, RDS Postgres, ALB, CloudFront), with the mistakes I already made written into the code.

## Problem

At the consultancy every new project runs on the same AWS pattern, and every new setup used to repeat the same mistakes. Each one cost hours or money, and none was obvious from the docs.

## What I found

Each of these actually happened. The fix sits in the code, next to a `LESSON` comment.

- **UTF-8 BOM in a JSON secret.** I wrote a secret from Windows PowerShell. PowerShell adds a byte order mark, ECS could not parse the JSON, tasks never started, and `terraform apply` aborted halfway. Fix: write secrets with `jsonencode` or boto3, and check the first byte before an apply. (`modules/ecs-service`)
- **SNS email subscription stuck in `PendingConfirmation`.** Terraform cannot confirm it, and AWS deletes unconfirmed subscriptions after about 3 days. Alarms reached nobody while apply was green. Fix: an output that says to click the link, plus `scripts/check-sns-subscription.sh`. (`modules/alarms`)
- **Listener rule replaced in the wrong order.** Changing an ALB listener rule forced a replace, Terraform deleted the old rule first, and a route was down for minutes. Fix: `create_before_destroy`, and bump the rule priority in the same apply (two rules cannot share one). (`modules/alb`)
- **Untagged Fargate cost.** ECS services without `propagate_tags` produced about 320 USD/month of Fargate cost that no project could claim in Cost Explorer. Fix: `propagate_tags = "SERVICE"` plus provider `default_tags`. (`modules/ecs-service`)
- **NAT gateways as a fixed cost.** For small apps a NAT gateway costs tens of USD per month per gateway, doing nothing most of the time. Fix: tasks run in public subnets with a public IP, but the task security group only accepts the ALB, and the ALB only accepts CloudFront. (`modules/network`, `modules/alb`)
- **Deploys without manual approval.** Required reviewers on environments are a paid feature for private repos on the free plan, so a deploy to prod has no human gate. The only safety net is a snapshot of the database right before the migration, and the pipeline must wait for it to be available. (`deploy.yml`)

## Options

- **NAT gateway vs public subnets.** NAT is the textbook answer. For a small app, I preferred public subnets with locked-down security groups: the same inbound exposure, no fixed NAT bill. The cost is that outbound traffic leaves through the task public IP. I would go back to NAT if I needed fixed egress IPs or had a compliance rule.
- **Open ALB vs CloudFront only.** Putting the ALB behind CloudFront gives the WAF a place to live. The ALB then has to refuse everything that did not come through it, which needs two layers: the CloudFront managed prefix list (network) and a secret header (application level, so another CloudFront distribution cannot reach it).
- **Password handling.** `manage_master_user_password = true` lets RDS keep the master password in Secrets Manager, so it never touches Terraform variables or my shell.
- **Terraform vs pipeline owning the task definition.** The pipeline registers new revisions, so Terraform ignores `task_definition` and `desired_count` on the service.
- **Known gap.** CloudFront to ALB is plain HTTP so the example needs no domain. For sensitive data, add an ACM certificate on a real domain and use `https-only` (noted in `modules/cloudfront`).

## What I built

```
modules/
  network/       VPC, public + private-data subnets, no NAT
  ecr/           repo with scan on push, immutable tags, lifecycle policy
  ecs-service/   cluster, task definition, service, CPU autoscaling 1 to 3, propagate_tags
  rds-postgres/  encrypted Postgres, deletion protection, 7 day backups, final snapshot
  alb/           ALB open only to CloudFront (prefix list) + origin secret header
  cloudfront/    distribution with WAF rate limit (WAF in us-east-1)
  alarms/        SNS topic and CloudWatch alarms (ECS CPU, 5xx, unhealthy hosts, RDS)
  github-oidc/   OIDC role for GitHub Actions, scoped to one repo and branch
environments/example/   only wires the modules together
.github/workflows/deploy.yml
```

The pipeline (`deploy.yml`) runs these steps in order, and stops at the first failure:

1. Assume the AWS role through OIDC (no long-lived keys in GitHub).
2. Docker build.
3. Trivy scan, blocking on CRITICAL, before anything is pushed.
4. Push to ECR.
5. RDS snapshot (id contains `predeploy`), then wait for `db-snapshot-available`.
6. Register a new task definition with the new image.
7. Run migrations as a one-off ECS task. A non-zero exit stops the deploy before the service is touched.
8. Update the service and wait until it is stable.
9. Smoke test `/health` through CloudFront.

`concurrency` uses `cancel-in-progress: false`: a running deploy is never cancelled halfway, and several merges in a row collapse into one deploy.

## How I tested it

- `terraform fmt -recursive` and `terraform validate` pass in `environments/example` (after `terraform init -backend=false`).
- `tests/test_workflow.py` (7 tests with pytest and PyYAML) parses the workflow and asserts that the safety steps exist and run in order, that Trivy blocks on CRITICAL, that a failed migration exits non-zero, that `cancel-in-progress` is false, and that no AWS access keys appear in the file.
- Not done for this public copy: `terraform apply` against a real account. The pattern comes from what I run for real projects. The evidence in this repo is validate and the workflow test, and the lessons above come from real incidents. Run `terraform plan` and read it before applying.

## Usage

1. Copy `environments/example`, set `project`, `alert_email`, `github_repo` and a free `vpc_cidr` (`aws ec2 describe-vpcs`). Configure the S3 backend in `providers.tf`.
2. `terraform init && terraform plan`, then `apply`.
3. Click the link in the SNS confirmation email, then `scripts/check-sns-subscription.sh <topic-arn>`.
4. Put the `deploy_role_arn` output and your names in the `env` block of `.github/workflows/deploy.yml` (placeholders use `123456789012` and `myapp`).
5. The service starts from an image tagged `bootstrap` (`initial_image_tag`): push one once, so the first tasks can start; the pipeline replaces it from then on. Then share the CloudFront URL. An empty origin answers with an error, not a page.

Tests: `pip install pytest pyyaml && pytest`.

Built with Claude Code as a pair programmer.
