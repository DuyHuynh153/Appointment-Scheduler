# Release process

Trunk-based with release candidates. One long-lived branch (`master`), two
environments (`dev`, `prod`), and one image per version, built once.

```
feat/* ──PR (ci.yml)──► master
                          │ squash merge
                          ▼
             release.yml: vX.Y.Z-rc.N → Docker Hub :X.Y.Z-rc.N → GitHub pre-release
                          │                         (later: auto-deploy dev)
                          ▼
             promote.yml (manual, input X.Y.Z-rc.N)
                          │ re-tag same image, no rebuild
                          ▼
                     vX.Y.Z → Docker Hub :X.Y.Z → GitHub release
                                            (later: deploy prod, with approval)
```

## Branches and commits

- Work on short-lived branches (`feat/...`, `fix/...`) and open a PR into `master`.
- PRs are **squash-merged**. The PR title becomes the commit on `master`, so it
  must follow [Conventional Commits](https://www.conventionalcommits.org/).
  `ci.yml` checks this.

| PR title | Bump |
|---|---|
| `feat: ...` / `feat(scope): ...` | minor |
| `type!: ...` or a `BREAKING CHANGE:` footer | major |
| anything else (`fix:`, `chore:`, `refactor:` ...) | patch |

Only the commit header counts; the body of a squash commit (the list of the PR's
commits) is ignored, except for a `BREAKING CHANGE:` footer.

## Versions

Calculated by [`ci/next_version.py`](../ci/next_version.py) (unit-tested in
`tests/unit/test_next_version.py`):

1. Take the latest stable tag `vX.Y.Z` (`v0.0.0` if none).
2. Bump it by the highest level found in the commits since that tag.
3. Number the RC after the existing `v<base>-rc.*` tags.

Example: stable `v1.2.0`, then `fix:` → `1.2.1-rc.1`, then `feat:` → `1.3.0-rc.1`,
then `fix:` → `1.3.0-rc.2`. Promoting `1.3.0-rc.2` creates `v1.3.0` on the same
commit; the next merge starts `1.3.1-rc.1` or `1.4.0-rc.1`.

The image's `VERSION` env var (shown by `/health`) is the RC it was built as. A
promoted image keeps it; the deploy step sets `VERSION` to the stable version.

## Workflows

| Workflow | Trigger | Does |
|---|---|---|
| `ci.yml` | PR into `master` | PR title check, `pytest`, UI build, `docker build` |
| `release.yml` | push to `master` (backend changes only; `frontend/` is ignored), or manual | Next RC → build + push to Docker Hub → tag + GitHub pre-release. Skips a commit that already has an RC |
| `promote.yml` | manual, input `rc_version` | Adds the `X.Y.Z` tag to the RC image (`docker buildx imagetools create`, no rebuild; refuses to overwrite) → tag + GitHub release |

`release.yml` and `promote.yml` share the `release` concurrency group, so versions
are never computed in parallel. Tags are created through `gh release create`
after the image is pushed, so every tag has an image.

## Registry

Images go to Docker Hub as `<DOCKERHUB_USERNAME>/appointment-scheduler`, which is
enough while this is a test project. Unlike ECR, Docker Hub tags can be
overwritten, so `promote.yml` checks that the stable tag does not exist before it
creates it. ECS can pull a public Docker Hub image directly; a private one needs
registry credentials in Secrets Manager. Moving to ECR later only changes the
login step and the image name.

## One-time setup

1. Docker Hub: create the repository `appointment-scheduler` (choose public or
   private; the free plan has one private repository), and an access token with
   **Read & Write** scope (Account settings → Personal access tokens).
2. GitHub → Settings → Secrets and variables → Actions:
   - Variable `DOCKERHUB_USERNAME`: your Docker Hub username.
   - Secret `DOCKERHUB_TOKEN`: the access token (not your password).
3. GitHub → Settings → General → Pull Requests: allow **squash merging** only, and
   set the default commit message to **Pull request title**.
4. GitHub → Settings → Branches: protect `master`: require a PR and the status
   checks `pr-title`, `test`, `frontend`, `docker-build`.

## Next phases

4. `infra/app/` Terraform stack per environment (ECS Fargate, ALB, RDS, Secrets
   Manager), created on demand and destroyed after use. The tasks pull the image
   from Docker Hub.
5. `deploy.yml` (`environment`, `version`): run migrations as a one-off ECS task,
   register a task definition with the image tag, update the service, wait for it
   to be stable, smoke-test `/health`. `dev` deploys after each RC; `prod` deploys
   after promote and needs approval through the GitHub `prod` environment.
   Rollback = deploy an older version.
