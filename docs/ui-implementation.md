# UI Implementation Tracker

Tracks the web UI and its versioned deployment on AWS. Decisions about the UI itself are in
[ADR-007](ADR/ADR-007.md); how to run it locally is in the [README](../README.md#web-ui).

**Last updated:** 2026-12-27

| Phase                         | Status              |
| ----------------------------- | ------------------- |
| 1. Catalog API and local UI   | Done                |
| 2. Prepare the repository     | Done                |
| 3. AWS infrastructure         | Done                |
| 4. Deploy and switch workflow | Done                |
| 5. Test on AWS, then destroy  | In progress         |

## Goal

Deploy the UI separately from the backend, and change the live version by changing one value in a
key-value store (KV), with no rebuild. This is a short-lived test: one environment, destroyed
after use.

## Phase 1: Catalog API and local UI

- [x] `GET /dealers`, `/service-types`, `/dealers/{id}/vehicles`, `/technicians`, `/bays`
- [x] Unit tests for the catalog service and endpoints (full suite: 77 passing)
- [x] React app in `frontend/`: book, list, filter and cancel appointments
- [x] Dark mode switch: follows the system until used, then remembers the choice
- [x] Checked in Chrome against a real API and PostgreSQL
- [x] Check with the Docker Compose stack
- [x] Commit and open a PR

## Phase 2: Prepare the repository

- [x] `release.yml`: add `frontend/**` and `ui-*.yml` to `paths-ignore`, so a UI-only change creates no backend RC
- [x] `ci.yml`: add a `frontend` job that runs `npm ci` and `npm run build` in `frontend/`
- [x] Review `docs/aws-infra.md` before committing it: the repository is public, and the file
      contains the SSO sign-in URL and user name

`ci/next_version.py` still reads every commit, so a `feat(ui):` commit raises the next backend
version. Accepted for this test.

## Phase 3: AWS infrastructure

```
Browser → CloudFront ─ /releases/* → S3, path unchanged
                     ─ /api/*      → 404 JSON (no backend on AWS yet)
                     ─ other paths → CloudFront Function reads "active" from the KV
                                     → S3 /releases/<active>/index.html
```

- [x] `infra/bootstrap`: add a role `gha-ui-test`, trusted only from `master`, limited to the UI
      resources and its own Terraform state. Applied locally, once
- [x] `infra/ui-test`: private S3 bucket (`force_destroy`), CloudFront distribution, CloudFront
      Function and CloudFront KeyValueStore
- [x] Terraform creates the KV but not the `active` key, so `apply` never undoes a version switch
- [x] The function returns a clear 503 page while `active` is not set
- [x] `.github/workflows/ui-infra.yml`: manual `plan` / `apply` / `destroy`

## Phase 4: Deploy and switch workflow

`.github/workflows/ui-deploy.yml`, run manually with an `action` and a `version`:

| Action   | Does                                                       |
| -------- | ---------------------------------------------------------- |
| `deploy` | Build, upload to `/releases/<version>/`, then set `active` |
| `switch` | Check that the version exists in S3, then set `active`     |

- [x] Build with the Vite base path `/releases/<version>/`, so a page always loads its own JS and CSS
- [x] `deploy` refuses to overwrite an existing version
- [x] Upload `index.html` last, and set `active` only after the upload succeeds
- [x] Cache headers: `no-cache` for `index.html`, one year and `immutable` for assets
- [x] Show the running version in the UI, so a switch is visible

## Phase 5: Test on AWS, then destroy

- [x] Run `ui-infra` with `apply`
- [x] Deploy the first version: the site shows it (deployed as `V1`; names are case-sensitive)
- [x] Deploy `V2`: the site shows `V2` after a reload
- [x] Switch to `V1`: the site shows `V1`, with no build
- [ ] Switch to a version that does not exist: the workflow fails and the site is unchanged
- [ ] Run `ui-infra` with `destroy`, then check that nothing is left. Kept running for now: phase C of
      [api-implementation.md](api-implementation.md) uses this stack

Workflows can be started only once they are on `master`, and the AWS role trusts only `master`,
so phases 2 to 4 must be merged first.

## Decisions

| Decision                                              | Reason                                                                                                         |
| ----------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| Store only the version in the KV, and the files in S3 | A switch or rollback changes one small value                                                                   |
| CloudFront KeyValueStore, not Vercel or Cloudflare    | Reuses the existing Terraform and OIDC setup; Vercel has rollback built in, so the KV would be pointless there |
| One environment, no RC or promote for the UI          | Enough to test the idea                                                                                        |

## Known limits

- The backend is not deployed on AWS, so the hosted UI can show versions but not book appointments.
- The hosted UI is public to anyone with the URL.
- A tab that is already open keeps its version until it is reloaded.
- The API accepts bookings in the past; the UI only hides those times.
- A vehicle conflict message shows the vehicle's ID instead of its name.
- The UI has no automated tests.
