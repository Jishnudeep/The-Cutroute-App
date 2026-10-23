# Progress Log: CutRoute Plan 1

Started: 2026-10-23

| Task | What changed | Test result | Surprises / Notes |
|---|---|---|---|
| Initial | Committed Plan 1 and Antigravity handoff docs | N/A | Branch: claude/relaxed-banach-8ec393 |
| Task 1 | Added dev dependencies to `pyproject.toml`, implemented `FakeSupabase`, `FakeQuery`, `FakeResponse`, `FakeUniqueViolation` in `backend/tests/fakes.py`, fixtures in `conftest.py`, modified `backend/config.py` for `.env`-less instantiation. | `pytest backend/tests -q`: 3 passed, 3 warnings in 0.04s | Pytest runs from worktree root against `backend/tests`; `pythonpath = ["..", "."]` handles `backend.*` imports. |
| Task 2 | Created `backend/schemas/common.py` with `StrEnum`s (`MuscleGroup`, `MealType`, `CardioType`, `Intensity`, `Gender`, `Goal`, `ActivityLevel`), numeric limits/constants, and Pydantic annotated types (`Age`, `HeightCm`, `WeightKg`, `Reps`, `SetWeightKg`, `Rpe`, `Name`, `Notes`). | `pytest backend/tests -q`: 36 passed in 0.08s | All 33 boundary tests and enum value assertions pass. |
| Task 3 | Updated `backend/services/calorie_calculator.py` with floor logic (1500 male, 1200 female), rate cap (`min(1.0, 0.01*weight)`), `PlanRefusedError` (BMI < 18.5, target >= current for lose), and protein=2.0g/kg. Updated `backend/schemas/profiles.py` with common types, weekly_rate_kg, timezone. Updated `backend/routers/profiles.py` to compare against `None` and return 422 on refusal. | `pytest backend/tests -q`: 46 passed in 0.10s | Legitimate zero-like values no longer falsely trip missing field checks. |
| Task 4 | Created `backend/services/dates.py` providing `local_date`, `today_in`, `month_bounds`, and `validate_timezone` using `zoneinfo` with `dateutil.tz` fallback for Windows. | `pytest backend/tests -q`: 53 passed in 0.36s | Windows lacks OS tzdata directory; `dateutil.tz` fallback handles IANA zones cleanly without new packages. |
| Task 5 | Live schema verified (all 12 CutRoute tables present, empty). Created `backend/migrations/006_cutroute_data_model.sql` with recommended fixes (no defaults on `local_date` and `exercise_name`, `target_reps_min <= target_reps_max` check), `docs/superpowers/notes/live-schema-probe.sql`, updated `.env.example`. | N/A (SQL migration prepared, awaiting owner to apply) | All 12 tables have 0 rows; cascade on `exercises` safe from touching non-CutRoute tables. |
| Task 6 | Replaced global anon client with `new_anon_client()`. Added multi-algorithm token verification (`verify_token` supporting HS256 and RS256/ES256 via cached JWKS). Added 202 response on unconfirmed signups, global scope signout (204). Implemented bootstrap profile on first `GET /api/profiles/me` with header timezone. | `pytest backend/tests -q`: 67 passed in 0.66s | Project JWKS probe showed live project uses ES256 EC keys. |
| Task 7 | Created exercise catalog (`backend/routers/exercises.py`, `backend/schemas/exercises.py`), `name_key` normalization and `starter_exercises.json` seed (60 exercises covering all 16 muscle groups). Refactored routines router and schemas to fetch exercises without embeds, support atomic replacement, and guard against deleting exercises referenced in routines (409). Wire `exercises.router` into `main.py` and seed on first profile load. | `pytest backend/tests -q`: 79 passed in 2.20s | Clean Red-Green TDD cycle. |
| Task 8 | Implemented idempotent workout sessions (`POST /start`, `GET /active`, `PUT /finish`, `DELETE`), set logging with bounds and catalog check (`POST /{id}/sets`), exercise previous performance and history with PR tracking (`workout_stats.py`, `estimate_1rm`, `session_volume`, `mark_prs`), and calendar/history windowed by profile local dates. | `pytest backend/tests -q`: 90 passed in 1.23s | Clean Red-Green TDD cycle. |
| Task 9 | Derived muscle recovery from logged sets and session end time. Updated `calculate_recovery` to anchor on `session_end`. Updated `POST /api/workouts/{id}/feedback` with `FeedbackIn`/`FeedbackOut` (omits `private_note`, 409 if not completed or already submitted). Updated `GET /api/workouts/recovery` for all 16 muscle groups (100% for untrained, elapsed-time proportional). | `pytest backend/tests -q`: 96 passed in 1.72s | Clean Red-Green TDD cycle. |
| Task 10 | Added `GET /health` unauthenticated health check, dynamic `CORS_ALLOW_ORIGINS`, exported `requirements.txt` via `uv export`, created `backend/Dockerfile` and `backend/.dockerignore`, and drafted `docs/deploy.md`. Waiting at Gate 2 for owner hosting account/deployment. | `pytest backend/tests -q`: 97 passed in 1.37s | Clean Red-Green TDD cycle. |

## Part A End-of-Part Review
- **Diff & Code Review Pass:**
  - Checked all files against Global Constraints: closed lists used everywhere (`MuscleGroup`, `MealType`, `CardioType`, etc.), numeric limits strictly enforced via Pydantic annotations (`Age`, `HeightCm`, `WeightKg`, `Reps`, `SetWeightKg`, `Rpe`, `rest_seconds` 0..3600), string bounds on `Name` (1..100) and `Notes` (max 2000).
  - Timezone safety: No naive datetimes generated or accepted without conversion. All local dates derived via `local_date(moment, profile.timezone)`.
  - Secrets safety: No keys or passwords hardcoded or committed. Default env-less configuration with optional JWKS or secret fallback.
  - Auth safety: Token verification supports HS256, RS256, and ES256 with 10-minute caching. Global sign-out without service role escalation.
  - Recovery safety: Single source of truth in backend derived from logged sets and session end time.
- **Suite Verification:** `uv run pytest backend/tests -q` -> 97 passed, 0 failed.
- **Stop-and-Ask Gates Status:**
  - Gate 1: Supabase migration 006 is prepared and held for owner approval to apply to live database.
  - Gate 2: Task 10 containerization & deployment notes prepared; held for owner hosting account credentials/direction.

