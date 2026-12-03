# terraform-aws-ecs-starter

[![CI](https://github.com/NSiguero/terraform-aws-ecs-starter/actions/workflows/ci.yml/badge.svg)](https://github.com/NSiguero/terraform-aws-ecs-starter/actions/workflows/ci.yml)

Terraform modules and a GitHub Actions deploy pipeline for a small web backend on AWS (ECS Fargate, RDS Postgres, ALB, CloudFront), with the mistakes I already made written into the code.

## Quick start

No AWS account needed. This runs `terraform fmt`, `terraform validate`, an offline `terraform test`, `tflint`, `ruff`, `mypy` and the pytest suite:

```bash
docker build -t terraform-aws-ecs-starter . && docker run --rm terraform-aws-ecs-starter
```

Native (needs Terraform >= 1.7, tflint and Python 3.11+, and a bash shell: Git Bash or WSL on Windows, not PowerShell):

```bash
pip install -r requirements-dev.txt && bash scripts/check.sh
```

## Problem

At my company every new project runs on the same AWS pattern, and every new setup used to repeat the same mistakes. Each one cost hours or money, and none was obvious from the docs.

## What I found

Each of these actually happened. The fix sits in the code, next to a `LESSON` comment.

- **UTF-8 BOM in a JSON secret.** I wrote a secret from Windows PowerShell. PowerShell adds a byte order mark, ECS could not parse the JSON, tasks never started, and `terraform apply` aborted halfway. Fix: write secrets with `jsonencode` or boto3, and check the first byte before an apply. (`modules/ecs-service`)
- **SNS email subscription stuck in `PendingConfirmation`.** Terraform cannot confirm it, and AWS deletes unconfirmed subscriptions after about 3 days. Alarms reached nobody while apply was green. Fix: an output that says to click the link, plus `scripts/check-sns-subscription.sh`, which fails on a pending subscription and also when the topic has none left (an expired one is just gone). (`modules/alarms`)
- **Listener rule replaced in the wrong order.** A listener rule replace (in current AWS provider versions only a `listener_arn` change forces one; priority and conditions update in place) made Terraform delete the old rule first, and a route was down for minutes. Fix: `create_before_destroy`, and bump the rule priority in the same apply (two rules cannot share one). (`modules/alb`)
- **Untagged Fargate cost.** ECS services without `propagate_tags` produced about 320 USD/month of Fargate cost that no project could claim in Cost Explorer. Fix: `propagate_tags = "SERVICE"` plus provider `default_tags`; the one-off migration task gets the same tags through `--propagate-tags`. (`modules/ecs-service`, `deploy.yml`)
- **NAT gateways as a fixed cost.** For small apps a NAT gateway in eu-west-1 costs about 0.048 USD/hour, roughly 35 USD/month per gateway plus data processing, even when idle. Fix: tasks run in public subnets with a public IP, but the task security group only accepts the ALB, and the ALB only accepts CloudFront. (`modules/network`, `modules/alb`)
- **Deploys without manual approval.** Required reviewers on environments are a paid feature for private repos on the free plan, so a deploy to prod has no human gate. The only safety net is a snapshot of the database right before the migration, and the pipeline must wait for it to be available. (`deploy.yml`)

## Options

- **NAT gateway vs public subnets.** NAT is the textbook answer. For a small app, I preferred public subnets with locked-down security groups: the same inbound exposure, no fixed NAT bill. The cost is that outbound traffic leaves through the task public IP. I would go back to NAT if I needed fixed egress IPs or had a compliance rule.
- **Open ALB vs CloudFront only.** Putting the ALB behind CloudFront gives the WAF a place to live. The ALB then has to refuse everything that did not come through it, which needs two layers: the CloudFront managed prefix list (network) and a secret header (application level, so another CloudFront distribution cannot reach it).
- **Password handling.** `manage_master_user_password = true` lets RDS keep the master password in Secrets Manager, so it never touches Terraform variables or my shell.
- **Terraform vs pipeline owning the task definition.** The pipeline registers new revisions, so Terraform ignores `task_definition` and `desired_count` on the service.
- **Known limitation: CloudFront to ALB is plain HTTP.** I did this so the example needs no domain. Viewers still get HTTPS, but the hop from CloudFront to the ALB is unencrypted, and the secret header travels over it. For sensitive data, add an ACM certificate on a real domain and use `https-only` (noted in `modules/cloudfront`).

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
.github/workflows/deploy.yml   example deploy pipeline (example; guarded with `if: github.repository != ...` so it never runs on this repo; remove the guard in your copy)
.github/workflows/ci.yml       lint, tests, Docker build
```

The pipeline (`deploy.yml`) runs these steps in order, and stops at the first failure:

1. Assume the AWS role through OIDC (no long-lived keys in GitHub).
2. Docker build.
3. Trivy scan, blocking on CRITICAL that has a fix (`ignore-unfixed: true`: a CRITICAL with no fix yet does not block), before anything is pushed. Build, scan and push are skipped when the commit tag is already in ECR, so re-running a failed deploy works with immutable tags.
4. Push to ECR.
5. RDS snapshot (id contains `predeploy`), then wait for `db-snapshot-available`.
6. Register a new task definition with the new image.
7. Run migrations as a one-off ECS task. A non-zero exit stops the deploy before the service is touched.
8. Update the service, wait until it is stable, then check that the primary deployment is the new task definition and its rollout is `COMPLETED`. Without that check a circuit-breaker rollback also looks stable and the smoke test would pass against the old code.
9. Smoke test `/health` through CloudFront.

`concurrency` uses `cancel-in-progress: false`: a running deploy is never cancelled halfway, and several merges in a row collapse into one deploy.

## How I tested it

- `terraform fmt -check -recursive`, `terraform validate` (after `terraform init -backend=false`) and `tflint` pass in `environments/example`; `terraform test` plans the example offline with mocked providers, including `create_oidc_provider = false` (an existing GitHub OIDC provider is looked up by URL); `ruff` and `mypy --strict` pass on the tests. CI runs all of it plus the Docker build on every push and pull request.
- `tests/test_workflow.py` (11 tests with pytest and PyYAML) parses the workflow and asserts that the safety steps exist and run in order, that Trivy blocks on CRITICAL, that a failed migration exits non-zero, that `cancel-in-progress` is false, that no AWS access keys appear in the file, and that every action in both workflows is pinned to a full commit SHA with its `vX.Y.Z` tag in a comment, that a failed rollout fails the job, that a re-run skips the push, and that no 12-digit number other than the placeholder account id appears.
- Not done for this public copy: `terraform apply` against a real account. The pattern comes from what I run for real projects. The evidence in this repo is validate and the workflow test, and the lessons above come from real incidents. Run `terraform plan` and read it before applying.

## Usage

1. Copy `environments/example`, set `project`, `alert_email`, `github_repo` and a free `vpc_cidr` (`aws ec2 describe-vpcs`). Configure the S3 backend in `providers.tf`.
2. `terraform init && terraform plan`, then `apply`.
3. Click the link in the SNS confirmation email, then `scripts/check-sns-subscription.sh <topic-arn>`.
4. Put the `deploy_role_arn` output and your names in the `env` block of `.github/workflows/deploy.yml` (placeholders use `123456789012` and `myapp`).
5. The service starts from an image tagged `bootstrap` (`initial_image_tag`): push one once, so the first tasks can start; the pipeline replaces it from then on. Then share the CloudFront URL. An empty origin answers with an error, not a page.

Checks: `scripts/check.sh` (see Quick start).

Built with Claude Code as a pair programmer.
