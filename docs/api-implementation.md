# API Deployment Tracker

Tracks the deployment of the backend API on AWS. Versions and images are described in
[release.md](release.md); the UI deployment is in [ui-implementation.md](ui-implementation.md).

**Last updated:** 2026-12-27

| Phase                        | Status      |
| ---------------------------- | ----------- |
| A. Foundation                | Done        |
| B. Run the API               | Done        |
| C. Connect the UI and test   | In progress |

## Goal

Run the API on AWS, and deploy a code change without touching Terraform. There is one
environment, `dev`, created for a test session and destroyed afterwards.

## Workflows

| Workflow                 | Does                                              | Runs                                            |
| ------------------------ | ------------------------------------------------- | ----------------------------------------------- |
| `release.yml` (exists)   | Build the `X.Y.Z-rc.N` image, push to Docker Hub  | Automatically, when backend code is merged      |
| `api-infra.yml` (new)    | Terraform `plan` / `apply` / `destroy`            | Manually, to create, change or remove the stack |
| `api-deploy.yml` (new)   | Run migrations, change the image, check `/health` | Manually, to change version or roll back        |

Which one to run:

| Change                                       | `api-infra` | `api-deploy`                                      |
| -------------------------------------------- | ----------- | ------------------------------------------------- |
| Code in `app/`, or a new migration           | No          | Yes                                               |
| Rollback                                     | No          | Yes, with an older version                        |
| Network, database size, load balancer        | Yes         | No                                                |
| Container environment variables, CPU, memory | Yes         | Yes, afterwards, so the service uses the new ones |
| First creation of the stack                  | Yes, first  | Yes, second                                       |

## Deploy flow

```
merge to master
  → release.yml: image X.Y.Z-rc.N on Docker Hub
  → api-deploy.yml (version = X.Y.Z-rc.N)
      1. Register a task definition with the new image; nothing uses it yet
      2. Run migrations as a one-off ECS task; on failure, stop: the old version keeps running
      3. Update the service: start the new task, wait for /health, stop the old task
      4. Check that the load balancer reports a healthy task
```

## Request flow

```
Browser ─HTTPS→ CloudFront ─ /*     → S3 (UI)
                           ─ /api/* → ALB → ECS Fargate task :8000 → RDS PostgreSQL 16 :5432
```

Each layer accepts traffic only from the layer before it. The task reads `DATABASE_URL` from
Secrets Manager.

## Names

| Item                         | Name                        |
| ---------------------------- | --------------------------- |
| Terraform directory          | `infra/api/`                |
| AWS resource prefix          | `api-dev`                   |
| Terraform state key          | `api-dev/terraform.tfstate` |
| IAM role for GitHub Actions  | `gha-api-dev`               |
| GitHub variable for the role | `AWS_API_ROLE_ARN`          |
| Workflow concurrency group   | `api-dev`                   |

## Phase A: Foundation

- [x] `infra/bootstrap`: add the role `gha-api-dev`, trusted only from `master`. Applied locally, once
- [x] Set the GitHub variable `AWS_API_ROLE_ARN`
- [x] `infra/api`: VPC, public and private subnets in two availability zones, security groups
- [x] `infra/api`: RDS PostgreSQL 16 without public access, and `DATABASE_URL` in Secrets Manager
- [x] `.github/workflows/api-infra.yml`: manual `plan` / `apply` / `destroy`
- [x] `release.yml`: add `.github/workflows/api-*.yml` to `paths-ignore`, so a workflow-only change
      creates no RC

**Done when:** `apply` succeeds and the database is `available`.

## Phase B: Run the API

- [x] `infra/api`: load balancer with a `/health` check, reachable only from CloudFront
- [x] `infra/api`: ECS cluster, task definition, service and a log group with limited retention
- [x] The service starts only `uvicorn`; the image's default command also runs migrations
- [x] The service is created with 0 tasks, and Terraform ignores later changes to its task
      definition and task count
- [x] `.github/workflows/api-deploy.yml`: the four steps of the deploy flow. The first deploy
      raises the task count to 1 after the migrations

The load balancer cannot be opened from a browser or a GitHub runner. Until Phase C, the smoke test
uses the target health and the version of the running task.

**Done when:** the target is healthy and the service runs the requested version.

## Phase C: Connect the UI and test

- [x] `infra/ui-test`: send `/api/*` to the load balancer, with caching off and all methods allowed
- [x] Set the GitHub variable `API_DOMAIN` to the load balancer address. The address changes when the
      API stack is re-created: update the variable, then run `ui-infra` with `apply`
- [ ] Run `api-infra` with `apply`, then `api-deploy`, so the tasks allow a database tunnel
- [ ] Run `ui-infra` with `apply` to add the route; the UI stack is still running
- [ ] View the database from a local computer ([database-access.md](database-access.md))
- [x] Load the sample data with `scripts/seed.py` as a one-off ECS task
- [ ] Book, list and cancel an appointment from the hosted UI
- [ ] Deploy a second version, then roll back to the first
- [ ] Deploy a version that does not exist: the workflow fails and the running version is unchanged
- [ ] Run `ui-infra` and `api-infra` with `destroy`, then check that nothing is left

**Done when:** an appointment can be booked from the UI on AWS, and both stacks are destroyed.

Workflows can be started only once they are on `master`, and the AWS role trusts only `master`, so
each phase is merged before it is tested.

## Decisions

| Decision                                         | Reason                                                                                     |
| ------------------------------------------------ | ------------------------------------------------------------------------------------------ |
| Separate `api-infra` and `api-deploy`            | A code change cannot alter the database or network by accident                             |
| Terraform does not manage the running version    | Otherwise the next `apply` would put the service back on an old image                      |
| Migrations run as their own step                 | Several tasks never migrate at the same time, and a failure stops the deploy               |
| Deploy existing images only                      | The tested image is the one that runs, and a rollback needs no build                       |
| Tasks in public subnets, no NAT Gateway          | They must pull from Docker Hub; a NAT Gateway costs over $30/month. Inbound stays blocked  |
| UI and API behind one CloudFront domain          | The UI calls the relative path `/api/v1`, so it needs no CORS and no rebuild               |
| Deploys are manual at first                      | The stack is often destroyed, and an automatic deploy would then fail                      |

## Cost

The stack is billed by the hour, even when unused: roughly **$0.08–0.10/hour**, or $2–2.5/day,
mainly for the load balancer, RDS, Fargate and public IPv4 addresses. This is an estimate, not a
quote. Left running, it passes the $5 monthly budget in two to three days, so destroy it after each
session.

## Known limits

- The API has no authentication: anyone with the URL can book and cancel. Use sample data only.
- `destroy` also deletes the database and its data.
- A rollback changes the code but not the database schema, so migrations must also work with the
  previous version.
- `/health` fails when the database is down, so ECS also replaces tasks during a database outage.
- Traffic between CloudFront and the load balancer is plain HTTP, because there is no custom domain
  for a certificate.
