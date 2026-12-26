# AWS Infrastructure: SQS + Lambda test stack

State as of **2026-10-18**. A throwaway SQS → Lambda stack, managed with Terraform and
deployed from GitHub Actions. It is **not** wired into the FastAPI app; it exists to
try out the SQS/Lambda/Terraform/OIDC workflow.

Current status: the test stack has been **destroyed**. The bootstrap and the account setup
are **intentionally kept** (see [§2.1](#21-decision-keep-the-bootstrap)).

---

## 1. Account and access

| Item                       | Value                                                                                         |
| -------------------------- | --------------------------------------------------------------------------------------------- |
| AWS account                | `061051249721` (alias `duyhuynh`), created 2026-10 with no free tier                          |
| Resource region            | **`ap-southeast-1`** (Singapore). Everything Terraform creates lives here                     |
| IAM Identity Center region | `us-east-1`. Used only for sign-in; it does not affect where resources go                     |
| Console sign-in            | Access portal **<sso-portal-url>** → user `<sso-user>` (MFA) → `AdministratorAccess`          |
| CLI profile                | `admin` (SSO) in `~/.aws/config`, with `region = ap-southeast-1` and `sso_region = us-east-1` |
| Root user                  | MFA enabled, no access keys. Do not use it day to day                                         |
| Cost guardrail             | AWS Budget `monthly-5usd`, which emails alerts at 85% and 100%                                |

```bash
aws sso login --profile admin
export AWS_PROFILE=admin
aws sts get-caller-identity
```

> The console often opens in `us-east-1` because that is where Identity Center lives.
> Switch to **ap-southeast-1**, or you will see no resources.

> `<sso-issuer-url>` is the SSO _issuer_
> URL that the CLI uses. Opening it in a browser returns 404.

---

## 2. What exists in AWS right now

### Persistent (bootstrap, applied locally, still exists)

| Resource                                                                                      | Name                                       | Cost                                            |
| --------------------------------------------------------------------------------------------- | ------------------------------------------ | ----------------------------------------------- |
| S3 bucket (Terraform state, versioned, SSE-S3, public access blocked, `force_destroy = true`) | `duyhuynh-tfstate-061051249721`            | Near $0, but **not** guaranteed free (see §2.1) |
| IAM OIDC provider                                                                             | `token.actions.githubusercontent.com`      | Free                                            |
| IAM role for GitHub Actions                                                                   | `gha-sqs-lambda-test`                      | Free                                            |
| IAM Identity Center, user `<sso-user>`, group `Admins`, permission set `AdministratorAccess`  | (created in the console, not in Terraform) | Free                                            |
| AWS Organizations (auto-created by Identity Center)                                           | —                                          | Free                                            |
| AWS Budget `monthly-5usd`                                                                     | —                                          | Free (the first two budgets are free)           |

### 2.1 Decision: keep the bootstrap

Decided on 2026-10-18: **keep the bootstrap** after destroying the test stack, so the
stack can be re-created with one workflow run, and so the same foundation can later be
used to connect the FastAPI app to SQS.

**Expected cost: $0.00–$0.01/month.** Only the S3 state bucket can be billed:

- **Storage:** a few KB (an empty state plus old versions kept by versioning), at about
  $0.025/GB-month. This is effectively zero.
- **Requests:** a few dozen GET/PUT per Terraform run, at about $0.005 per 1,000. There
  are none while no workflow runs.
- S3 is **not** part of AWS's "Always Free" offers (unlike SQS and Lambda), and this
  account has no free tier, so tiny charges are possible. AWS rounds to the cent.

Everything else that remains is free: IAM, the OIDC provider, Identity Center,
Organizations and the budget. The `monthly-5usd` budget alerts on anything unexpected.

**Security trade-off:** anyone who can push to `master` can run the workflow and create
`sqs-lambda-test-*` resources in this account. This is acceptable for a single-owner repo.
**Revisit this if collaborators get push access**, for example by protecting `master` or
destroying the bootstrap.

**Revisit the decision** when the test stack is no longer needed. Then follow
[Remove everything](#remove-everything-no-more-testing).

### Ephemeral (test stack, currently destroyed)

Created by `apply` and removed by `destroy`, with 7 resources in `ap-southeast-1`:

| Resource                                                                           | Name                                                |
| ---------------------------------------------------------------------------------- | --------------------------------------------------- |
| SQS main queue (long polling 20s, visibility 60s, redrive to DLQ after 3 receives) | `sqs-lambda-test-queue`                             |
| SQS dead-letter queue (4-day retention)                                            | `sqs-lambda-test-dlq`                               |
| Lambda (python3.12, 128 MB, 10s timeout)                                           | `sqs-lambda-test-fn`                                |
| Lambda execution role + inline policy                                              | `sqs-lambda-test-fn-role` / `consume-queue-and-log` |
| CloudWatch log group (7-day retention)                                             | `/aws/lambda/sqs-lambda-test-fn`                    |
| Event source mapping (batch 10, `ReportBatchItemFailures`, max concurrency 2)      | (UUID)                                              |

All Terraform-managed resources are tagged `project = sqs-lambda-test`, `managed_by = terraform`,
and `stack = bootstrap | sqs-lambda-test`. Use **Resource Groups → Tag Editor** to find
anything left behind.

---

## 3. Repository layout

```
infra/
  bootstrap/              # applied LOCALLY with the admin profile; local state (gitignored)
  sqs-lambda-test/        # applied by GitHub Actions; state in S3
    build/                # generated Lambda zip (gitignored)
lambdas/
  sqs_test/handler.py     # stdlib-only; {"fail": true} fails on purpose to test the DLQ path
.github/workflows/
  sqs-lambda-test.yml     # manual workflow_dispatch: plan | apply | destroy
```

### Why two stacks

The bootstrap creates what CI needs to run at all (credentials and a state bucket), so CI
cannot create it: a chicken-and-egg problem. It is applied once from a laptop and rarely
changes. Everything else goes through CI.

The bootstrap state lives only at `infra/bootstrap/terraform.tfstate` on the local
machine, and it is gitignored. **Keep a backup.** Without it, the bootstrap resources must
be deleted by hand in the console (one bucket, one OIDC provider, one role).

### CI permissions model

- GitHub authenticates via **OIDC**. There are no AWS keys in GitHub.
- The trust policy only allows `repo:…/Appointment-Scheduler…:ref:refs/heads/master`.
  The workflow refuses to run on other branches, and it must not declare an `environment:`,
  because that changes the OIDC `sub` claim.
- The role can only manage resources named **`sqs-lambda-test-*`**, plus state objects
  under `s3://<bucket>/sqs-lambda-test/*`. It cannot modify its own role, which is
  intentionally named `gha-…`.
- GitHub repo **Variables** (not secrets): `AWS_ROLE_ARN`, `AWS_REGION`, `TF_STATE_BUCKET`.

---

## 4. Runbooks

### Re-create the test stack

GitHub → **Actions → sqs-lambda-test → Run workflow** (branch `master`) → `plan`, then `apply`.
The queue URL appears in the run summary. You can also use the CLI:

```bash
gh workflow run sqs-lambda-test.yml -f action=apply && gh run watch
```

### Test it

```bash
export AWS_PROFILE=admin
Q=$(aws sqs get-queue-url --queue-name sqs-lambda-test-queue --query QueueUrl --output text)
DLQ=$(aws sqs get-queue-url --queue-name sqs-lambda-test-dlq --query QueueUrl --output text)

aws logs tail /aws/lambda/sqs-lambda-test-fn --follow                    # separate terminal
aws sqs send-message --queue-url "$Q" --message-body '{"hello":"world"}' # → "processed"
aws sqs send-message --queue-url "$Q" --message-body '{"fail":true}'     # → retried 3x, then DLQ
aws sqs get-queue-attributes --queue-url "$DLQ" --attribute-names ApproximateNumberOfMessages
```

### Tear down after testing

Run the workflow with `destroy`. **Always do this when you finish.** While the stack
exists, Lambda polls SQS continuously, even when the queue is empty, and each poll counts
as an SQS request.

Verify that nothing is left:

```bash
aws sqs list-queues --queue-name-prefix sqs-lambda-test
aws lambda list-functions --query 'Functions[].FunctionName'
```

An empty `sqs-lambda-test/terraform.tfstate` (~180 bytes) remaining in the bucket is expected.

### Grant CI a new permission

When CI fails with `AccessDenied … <action> on <arn>`, add that action to
`infra/bootstrap/main.tf` (`data.aws_iam_policy_document.github_permissions`), then apply
**locally**:

```bash
cd infra/bootstrap && terraform plan && terraform apply
```

New resources in the test stack must keep the `sqs-lambda-test-` name prefix, or CI
cannot manage them.

### Remove everything (no more testing)

Not done yet. The bootstrap is intentionally kept (§2.1). When you decide to remove it,
the order matters:

1. Destroy the test stack via the workflow first. Its state lives in the bucket about
   to be deleted.
2. Destroy the bootstrap locally. This needs the local state file:
   ```bash
   export AWS_PROFILE=admin && aws sso login --profile admin
   cd infra/bootstrap
   terraform plan -destroy   # expect: 7 to destroy
   terraform destroy         # force_destroy = true also removes old object versions
   ```
3. Verify that the bootstrap is gone:
   ```bash
   aws s3 ls | grep tfstate                          # nothing
   aws iam get-role --role-name gha-sqs-lambda-test  # NoSuchEntity
   aws iam list-open-id-connect-providers            # empty list
   ```
4. Delete the three GitHub repo variables:
   `gh variable delete AWS_ROLE_ARN`, `gh variable delete AWS_REGION`,
   `gh variable delete TF_STATE_BUCKET`.
5. Keep the Identity Center user and the budget. They are free, and they are the safe
   way to sign in instead of using root. The Terraform code stays in the repo; to rebuild,
   apply the bootstrap locally and re-create the three variables.

---

## 5. Gotchas learned the hard way

- **GitHub's OIDC `sub` includes immutable IDs.** GitHub sends
  `repo:DuyHuynh153@87678876/Appointment-Scheduler@1326922400:ref:refs/heads/master`,
  not `repo:DuyHuynh153/Appointment-Scheduler:…`. The trust policy accepts both
  (`github_repo_with_ids` and `github_repo` variables). The symptom of a mismatch is
  `configure-aws-credentials` looping on "Assuming role with OIDC".
- **Debug OIDC failures with CloudTrail.** The rejected `sub` is shown as
  `userIdentity.userName`:
  ```bash
  aws cloudtrail lookup-events --region ap-southeast-1 \
    --lookup-attributes AttributeKey=EventName,AttributeValue=AssumeRoleWithWebIdentity \
    --max-results 3 --query 'Events[].CloudTrailEvent' --output text
  ```
- **Provider lock file needs Linux hashes** for CI. After changing providers, run
  `terraform providers lock -platform=darwin_arm64 -platform=linux_amd64` and commit
  `.terraform.lock.hcl`.
- **Workflows must live in `.github/workflows/`** and be on the default branch before
  "Run workflow" appears.
- **Cost traps to avoid:** customer-managed KMS keys ($1/month each), Lambda in a VPC
  (needs a NAT Gateway, ~$30+/month), log groups without retention, and the Cost
  Explorer API ($0.01 per call; use the Billing console instead).
- The Terraform version is pinned in the workflow (`1.13.4`). Local is currently 1.15.x;
  both satisfy `required_version >= 1.10`.
