# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Working mode: the user writes the code

The user codes by hand in this repo. Claude must **not** implement code.

- Do not create, edit, move or delete code or config files: app code, tests, migrations, scripts, `frontend/`, `infra/`, workflows, Docker files, dependency files. This includes changes made through shell commands, code generators, formatters, `npm install <pkg>` or subagents.
- Put the code in the reply instead, for the user to type. For every block, state:
  1. the file path, and whether the file is **new** or **existing**;
  2. for an existing file, the exact place: the function or section, and the line to add after or the lines to replace;
  3. the code, in its own fenced block, one block per location.
- Explain every block, right next to it, so the user learns from it rather than just copying:
  1. **Purpose:** what the block does and where it fits in the whole feature;
  2. **Why this way:** why it is needed, why this approach over the obvious alternative, and what breaks without it;
  3. **Key lines:** any line whose meaning or value is not obvious (settings, permissions, magic values, unfamiliar syntax).
- Before the first block of a multi-block task, give a short overview of how the blocks work together.
- Order the blocks so that each step can be checked, and end with the command to verify it and the expected output.
- Reading files, searching, and running tests or builds are allowed. When asked to check the user's code, report problems and show the fix; do not apply it.
- Markdown docs may be edited when the user asks.
- A request such as "implement", "fix" or "start phase 3" means "show me the code". Edit code files only if the user explicitly lifts this rule for that task.

## Project

Vehicle service appointment scheduler API: FastAPI (sync) + SQLAlchemy 2 (sync) + PostgreSQL 16 (psycopg v3) + Alembic + structlog. Python 3.12. Design intent lives in `IMPLEMENTATION_PLAN.md` (business rules §9, API §10, DB §11, observability §12, testing §13), `docs/architecture.md`, and `docs/ADR/ADR-00{1..6}.md` — code comments reference these sections, so check them before changing behavior.

## Commands

```bash
# Tests (unit suite needs no DB or server)
.venv/bin/python -m pytest -q
.venv/bin/python -m pytest tests/unit/test_booking_service.py::TestCreateAppointmentSuccess -q   # single class/test
.venv/bin/python -m pytest -k overlap -q

# Full stack (API runs `alembic upgrade head` before uvicorn on startup)
docker compose up --build
docker compose exec api python scripts/seed.py      # idempotent seed with fixed IDs (see README)

# Migrations (DATABASE_URL comes from Settings / .env, not alembic.ini)
alembic upgrade head
alembic revision --autogenerate -m "..."

# Local dev server
uvicorn app.main:app --reload

# UI (needs the API on :8000; Vite proxies /api to it)
cd frontend && npm install && npm run dev
npm run build        # type-checks, then builds to frontend/dist
```

Dev deps: `pip install -r requirements-dev.txt`. No linter/formatter is configured. Note: in `docker-compose.yml` Postgres is published on host port **5433** (`.env.example` still points at 5432), so adjust `DATABASE_URL` when running the app or Alembic from the host.

## Architecture

Strict layering: **Middleware → API (`app/api/v1`) → Services (`app/services`) → Repositories (`app/repositories`) → Postgres.**

- **API layer** only maps HTTP ↔ Pydantic DTOs (`app/schemas`). Services are injected via `app/api/deps.py` (`get_booking_service`, `get_availability_service`), which is the override point for tests.
- **Services own business rules and the transaction boundary.** `BookingService.create_appointment` does validate → lock → overlap check → insert → `commit()` (rollback on any exception). Repositories must never commit or contain decisions; `BaseRepository.add` only flushes.
- **Concurrency (ADR-005):** no-overlap is enforced only in `BookingService` via `SELECT ... FOR UPDATE` (`lock_for_update` on vehicle, technician, bay repos) re-checked inside the transaction. Candidates are listed in PK order to avoid deadlocks. There is no DB exclusion constraint. `AvailabilityService` is a read-only snapshot and takes no locks.
- **Intervals are half-open `[start, end)`**; `end_time = start_time + service_type.duration_minutes` (client never supplies duration, technician, or bay — schemas use `extra="forbid"`).
- **UTC everywhere:** naive `start_time` is rejected at the schema layer (`app/utils/time.py`), and the engine pins `timezone=UTC` per connection (`app/db/session.py`). Business hours are system-wide settings, not per-dealer.
- **Cancellation is soft** (ADR-006): `status → CANCELLED`; cancelling twice raises `ConflictError` → 409.
- **Errors:** services raise framework-agnostic `DomainError` subclasses (`NotFoundError`→404, `ValidationError`→422, `ConflictError`→409) from `app/core/exceptions.py`; centralized handlers render `{"code","message","correlation_id"}`. Don't raise `HTTPException` from services.
- **Observability (ADR-003):** `CorrelationIdMiddleware` sets `correlation_id` (propagated from `X-Correlation-ID`) and a fresh `request_id` on `request.state` and structlog context; correlation id is echoed in the response header.
- **Feature toggles (ADR-004):** `ENABLE_AUTO_ASSIGN`, `ENABLE_OVERLAP_VALIDATION`, `ENABLE_STRUCTURED_LOGGING` in `app/core/config.py` (`get_settings()` is `lru_cache`d). With auto-assign off, `BookingService` uses the explicit `technician_id`/`bay_id` path.
- **Models:** UUIDv7 PKs + `created_at`/`updated_at` via `app/models/mixins.py`. New models must be imported in `app/models/__init__.py` so Alembic autogenerate sees them.

## Frontend

`frontend/` is a React + Vite + TypeScript app (ADR-007), independent of the Python code. It always calls the relative path `/api/v1` (`src/api.ts`), so the same build works in every environment and the API needs no CORS. Dates and times are shown in UTC to match business hours.

## Testing approach

Unit tests (`tests/unit`) exercise services with no DB: services construct their own repositories in `__init__`, and `tests/unit/conftest.py` swaps the repo attributes (`service.vehicles`, `service.appointments`, …) for in-memory fakes (`FakeSimpleRepo`, `FakeAppointmentRepo`) after construction, with a `MagicMock` session. When a service starts calling a new repository method, add it to the corresponding fake. `tests/integration/` is currently empty.

## Release

Trunk-based with release candidates, described in `docs/release.md`. PRs into `master` are squash-merged and their titles must follow Conventional Commits, because `ci/next_version.py` derives `X.Y.Z-rc.N` from them. `release.yml` publishes an RC image to Docker Hub on each merge; `promote.yml` adds the stable tag to an RC image without rebuilding it.

## Language

- Explanations and conversational replies to the user: **Vietnamese**.
- Everything else must be in **English**: code, code comments, docstrings, generated files and docs, commit messages, PR descriptions, log messages, search queries, and tool/command inputs.
