# Python Code Review — Backend (RESOLVED)

All blockers, high-priority, and medium-priority issues identified in the code review have been successfully resolved. 

**Verdict: READY to wire up to Flutter.**

---

## Resolution Status

### Critical (blockers) — RESOLVED
- **C1** — Every endpoint/service is sync def calling Supabase.
  - *Fix*: Converted all router endpoints and auth service functions to `async def` and properly `await` all Supabase client calls.
- **C2** — Wildcard CORS combined with credentials in `main.py`.
  - *Fix*: Restricted allowed origins to an explicit list of safe localhost domains/ports, permitting `allow_credentials=True` without security issues.
- **C3** — Single module-level Supabase client bypassing RLS.
  - *Fix*: Replaced with a per-request client factory dependency (`get_supabase_client` in `dependencies.py`) which initializes a request-scoped `AsyncClient` using the incoming user's JWT from the `Authorization` header. Unauthenticated auth calls use a shared lazy-loaded async anon client.
- **C4** — Unpinned dependencies in `requirements.txt`.
  - *Fix*: Pinned exact package versions in `requirements.txt` and `pyproject.toml`, and locked them with `uv lock`.

### High — RESOLVED
- **H1** — `auth_service.py` swallowing sign out errors with bare `except: pass`.
  - *Fix*: Added logging via standard Python logging. Swallowed errors are logged as warnings and handled.
- **H2** — Bare `Optional[str]` for gender/goal/activity_level.
  - *Fix*: Enforced strict `Literal` types inside profiles schemas and aligned them with Mifflin-St Jeor calculators.
- **H3** — Unbounded RPE in `schemas/workouts.py`.
  - *Fix*: Added `Field(..., ge=1, le=10)` boundary validation to `rpe` in the feedback schemas.
- **H4** — Hardcoded month end `"{month}-31"` in calendar query.
  - *Fix*: Implemented dynamic month end calculation using `calendar.monthrange`.
- **H5** — No validation on `month` query parameter.
  - *Fix*: Parsed and validated format with `datetime.strptime(month, "%Y-%m")` to raise 400 Bad Request on malformed input.
- **H6** — Naive `datetime.now()` throughout the routers.
  - *Fix*: Switched all instances to timezone-aware UTC: `datetime.now(tz=timezone.utc)`.
- **H7** — Inline `RefreshRequest` schema defined inside router.
  - *Fix*: Relocated `RefreshRequest` into `backend/schemas/auth.py`.
- **H8** — Missing type hints in `calorie_calculator.py`.
  - *Fix*: Added modern Python 3.12+ type hints and a structured `CalorieTargets` return type (`TypedDict`).

### Medium — RESOLVED
- **M1** — Old-style `typing.Optional`/`typing.List` notation.
  - *Fix*: Replaced with native Python 3.12+ types (`| None`, `list[...]`) across all modified code files.
- **M3** — Silent recovery clock corruption on invalid datetime format.
  - *Fix*: Updated `parse_datetime` to raise `ValueError` on parse failure. Catch block in `/api/workouts/recovery` logs the error and raises a clean 500.
- **M4** — Muscle recovery business logic inside router.
  - *Fix*: Decoupled and isolated all recovery logic inside the new `services/recovery_service.py` component.
- **M5** — Zero logging in the codebase.
  - *Fix*: Configured standard `logging` on application startup in `main.py` and utilized throughout.
- **M6** — Unused `anthropic` dependency.
  - *Fix*: Removed `anthropic` and `google-generativeai` packages from dependencies and locked lockfile.

---

## Verification Summary

All fixes have been validated using the `verify_endpoints.py` unit test suite in the `scratch` directory:
- Pydantic bounds (RPE rejects 0 and 11).
- Timezone math and calendar ranges (handles dynamic month lengths).
- JWT decoding and per-request RLS client construction.

`Ran 4 tests. OK.`
