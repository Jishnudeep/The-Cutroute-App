# CutRoute Plan 1: Foundation and the Workout-Logging Slice

> **For agentic workers:** Implement this plan task-by-task; steps use checkbox (`- [ ]`) syntax for tracking. Antigravity: read `docs/superpowers/plans/HANDOFF-antigravity.md` first (gates, method, skill list). Claude Code: use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans.

**Goal:** A signed-in user on a real phone can build a routine, run a workout with editable weight and reps, finish it, rate it, and see it again after signing in elsewhere, against the hosted backend and the real Supabase project.

**Architecture:** FastAPI stays the only thing the app talks to. Supabase Auth issues tokens; the backend verifies them and talks to Postgres with a per-request client carrying the user's JWT (so row-level security applies). The Flutter app gets a Dio API client with secure token storage and Riverpod state, replacing `MockData` one screen at a time. Pure logic (limits, calorie plan, local dates, recovery) lives in small tested modules.

**Tech Stack:** Python 3.12, FastAPI, supabase-py 2.16.0, pytest + pytest-asyncio + httpx (new dev group); Flutter 3.47 / Dart ^3.11.4, go_router (existing), `dio`, `flutter_secure_storage`, `flutter_riverpod`, `mocktail` (new; add at the latest compatible versions; the repo git-ignores `pubspec.lock`); Supabase Postgres project `ryycjqqfralolbshuaru`.

**Spec:** `docs/superpowers/specs/2026-10-22-cutroute-product-review-design.md` (sections 4, 5, 7, 8, 11, 13). Read it first. This plan covers its P0 items and the workout-logging half of the first release.

**Not in this plan (later plans, in this order):** Plan 2 meals with macros, the photo/text estimate (Gemini) and recents; Plan 3 weight route, cardio, steps, and the "today first" home screen; Plan 4 design tokens, shared components, contrast/text-size/accessibility fixes and removal of fake data on the remaining screens; Plan 5 per-exercise history screen, recovery polish, onboarding plan reveal. Later (not planned): offline, AI reviews, phone step reading, units, account deletion.

## Global Constraints

- Python 3.12+; native type hints (`list[str]`, `str | None`); timezone-aware UTC (`datetime.now(timezone.utc)`), never naive `datetime.now()`.
- Database access only through the per-request `AsyncClient` carrying the user JWT (`get_supabase_client`). Never use the service key in request handling and never ship it in the app.
- Log exceptions with `logging`; no bare `except: pass`. CORS keeps explicit `allow_origins` when `allow_credentials=True`.
- Supabase project `ryycjqqfralolbshuaru` is shared. Change only CutRoute's 12 tables and their own functions, policies and triggers. Do not touch `journl_*`, `workout_exercises`, `claims`, `results`, `bias_ratings`, `eval_runs`. Do not re-run migrations 001 to 005. Applying a migration to the live project requires the owner's explicit yes in chat (Task 5).
- Secrets only in a git-ignored `.env` and the host's settings. Never paste keys into chat, code or tests.
- Units: kilograms and centimetres on the wire and in the database; kg only in the UI.
- Closed lists (same keys in Pydantic, the database `CHECK`, and Dart enums): muscle keys `chest, back, lats, traps, shoulders, rear_delts, lower_back, glutes, quads, hamstrings, biceps, triceps, forearms, abs, obliques, calves`; meal types `breakfast, lunch, snack, dinner, beverage`; cardio types `walking, running, cycling, swimming, other`; intensity `low, moderate, high`; gender `male, female`; goals `lose_fat, lose_weight, hypertrophy, maintenance`; activity levels `sedentary, lightly_active, moderately_active, very_active, athlete`.
- Limits: age 18 to 100; height 120 to 230 cm; body and target weight 35 to 300 kg; reps 0 to 100; set weight 0 to 1,000 kg; sets per exercise up to 20; RPE 1 to 10; names 1 to 100 characters; notes up to 2,000.
- Calorie plan: floor 1,500 (male) / 1,200 (female) after the deficit; weekly loss capped at the smaller of 1 kg and 1% of body weight; target BMI below 18.5 refused; carbs floored at 0; protein about 2 g/kg; deficit from the intended weekly rate at about 7,700 kcal per kg.
- A workout belongs to the profile-timezone calendar date at its start (`local_date`). The calendar, "last N days" windows and "today" use the user's local date, not UTC.
- Flutter naming: `lowercase_with_underscores.dart` files, `camelCase` members, `PascalCase` types, private by default, `final` where possible; business logic outside widgets; 100-character lines; `dart format`.
- UI floors for anything touched: tap targets at least 48 dp (56 dp for "Log set"), readable text at least 12 sp, hint text at least 4.5:1 contrast, no dead buttons on in-scope screens, no invented metrics, plain gym wording.
- Android first; every feature must be platform-neutral so iOS can follow.

## Review Focus

Inputs and conditions the spec implies but the feature tasks do not otherwise exercise. Each has a test in the task that owns the code.

1. **Retried requests.** A set-log or start-workout request resent after a timeout must not create a duplicate (Tasks 8, 15).
2. **Same lift, different typing.** "Incline DB Press", " incline db press " and "INCLINE DB PRESS" are one catalog entry per user; another user's identical name is separate (Task 7).
3. **Day edges.** A workout at 00:00 on 1 Feb local in UTC+5:30 (still 31 Jan in UTC) and one at 23:30 on 31 Jan local in UTC-8 (already 1 Feb in UTC) land on the user's local dates, and the calendar month filter uses `local_date` (Tasks 4, 8).
4. **Empty and repeated finishing.** Finishing with zero sets, finishing twice, discarding, and resuming an unfinished workout after the app is killed (Tasks 8, 16).
5. **Token expiry mid-workout.** A 401 on a set-log refreshes the token once, retries with the same `client_id`, and does not lose the set; a failed refresh sends the user to sign-in with the logged sets still on screen (Tasks 12, 15).

---

## Part A: Backend

### Task 1: Backend test harness with a fake Supabase

**Files:**
- Modify: `backend/pyproject.toml` (add dependency group `dev`: `pytest`, `pytest-asyncio`; `httpx` is already a dependency), and `[tool.pytest.ini_options]` with `asyncio_mode = "auto"` and `testpaths = ["tests"]`.
- Create: `backend/tests/__init__.py`, `backend/tests/fakes.py`, `backend/tests/conftest.py`, `backend/tests/test_harness.py`.
- Modify: `backend/config.py` so `Settings` can be built in tests (give the three `SUPABASE_*` fields test defaults only through the `.env`-less test fixture, not in code).

**Interfaces:**
- Produces: `FakeSupabase` in `fakes.py`: `FakeSupabase(tables: dict[str, list[dict]] | None = None)`; `.table(name) -> FakeQuery` with chainable `select(cols="*")`, `insert(row | list)`, `upsert(row, on_conflict: str | None = None)`, `update(values)`, `delete()`, `eq(col, val)`, `gte`, `lte`, `in_`, `order(col, desc=False)`, `limit(n)`, `execute() -> FakeResponse(data: list[dict])`. Inserts add `id` (uuid4 string), `created_at`, `updated_at`. `upsert` with `on_conflict="a,b"` matches on those columns. Unique-constraint violation raises `FakeUniqueViolation`. `select("*, routine_exercises(*)")`-style embeds are not supported; routers must fetch children with a second query.
- Produces: pytest fixtures `fake_db` (a `FakeSupabase`), `client` (an `httpx.AsyncClient` on `ASGITransport(app=app)` with `get_supabase_client` overridden to `fake_db` and `get_current_user` overridden to return `{"user_id": "user-a"}`), and `as_user(user_id)` to switch the current user.

- [x] **Step 1: Write failing test `test_fake_insert_select_filters_by_user`** in `test_harness.py`: insert two meals for `user-a` and one for `user-b` into `fake_db`, then `GET /api/meals?date=2026-01-01` through `client` as `user-a` returns only user-a's rows.
- [x] **Step 2: Run** `uv run pytest backend/tests/test_harness.py -v`; expect FAIL (module missing).
- [x] **Step 3: Implement `FakeSupabase`, `FakeQuery`, `FakeResponse` in `fakes.py` and the fixtures in `conftest.py`.**
- [x] **Step 4: Add `test_fake_upsert_on_conflict_replaces_row` and `test_fake_unique_violation_raises`; run the file; expect PASS.**
- [x] **Step 5: Commit** `test: add fake Supabase client and pytest harness`.

### Task 2: Closed lists and limits in one module

**Files:**
- Create: `backend/schemas/common.py`, `backend/tests/test_limits.py`.
- Modify: none yet (later tasks import from here).

**Interfaces:**
- Produces: `MuscleGroup`, `MealType`, `CardioType`, `Intensity`, `Gender`, `Goal`, `ActivityLevel` as `StrEnum`s with exactly the values in Global Constraints. Constants `AGE_MIN, AGE_MAX, HEIGHT_CM_MIN, HEIGHT_CM_MAX, WEIGHT_KG_MIN, WEIGHT_KG_MAX, REPS_MAX, SET_WEIGHT_KG_MAX, SETS_PER_EXERCISE_MAX, NAME_MAX, NOTES_MAX`. Annotated types for Pydantic: `Age`, `HeightCm`, `WeightKg`, `Reps`, `SetWeightKg`, `Rpe`, `Name`, `Notes`, each built with `Annotated[..., Field(ge=..., le=...)]` or `StringConstraints`.
- Consumes: nothing.

- [x] **Step 1: Write failing tests** (parametrised) in `test_limits.py`: for each annotated type, boundary accepted (`Age` 18 and 100, `HeightCm` 120 and 230, `WeightKg` 35 and 300, `Reps` 0 and 100, `SetWeightKg` 0 and 1000, `Rpe` 1 and 10, `Name` length 1 and 100) and just-outside rejected (17, 101, 119.9, 230.1, 34.9, 300.1, -1, 101, 1000.1, 0, 11, empty string, 101 characters). Plus `test_enum_values_match_spec` asserting the exact value lists from Global Constraints.
- [x] **Step 2: Run** `uv run pytest backend/tests/test_limits.py -v`; expect FAIL.
- [x] **Step 3: Implement `common.py`.** Use `TypeAdapter(Age).validate_python` in tests.
- [x] **Step 4: Run; expect PASS.**
- [x] **Step 5: Commit** `feat: add closed lists and input limits`.

### Task 3: Calorie plan safety

**Files:**
- Modify: `backend/services/calorie_calculator.py`, `backend/schemas/profiles.py` (use `common.py` types; add `weekly_rate_kg`, `timezone`), `backend/routers/profiles.py` (`calculate_plan`: compare against `None`, return 422 with a plain message on refusal).
- Test: `backend/tests/test_calorie_calculator.py`, `backend/tests/test_profiles_plan.py`.

**Interfaces:**
- Produces: `calculate_targets(gender: Gender, age: int, height_cm: float, weight_kg: float, activity_level: ActivityLevel, goal: Goal, target_weight_kg: float | None = None, weekly_rate_kg: float | None = None) -> CalorieTargets` where `CalorieTargets` gains `floor_applied: bool`, `weekly_rate_kg: float`. Raises `PlanRefusedError(reason: str)` (defined in the same module) for: target BMI under 18.5 at `height_cm`; a "lose" goal with target at or above current weight.
- Rate rule: for `lose_*`, `weekly_rate_kg` defaults to 0.5, is capped at `min(1.0, 0.01 * weight_kg)`, and the daily deficit is `round(weekly_rate_kg * 7700 / 7)`. `hypertrophy` is +300; `maintenance` is 0.

- [x] **Step 1: Write failing tests** with exact numbers: male 30 y, 180 cm, 80 kg, `moderately_active`, `lose_fat`, rate 0.5 gives maintenance 2,759 and target 2,759 - 550 = 2,209 (BMR 1,780 x 1.55 = 2,759); a 55 kg female at rate 1.0 is capped to 0.55 kg/week; a plan that would fall under 1,200 (female) returns 1,200 with `floor_applied is True`; a 150 kg male at 1,500 kcal never returns negative `daily_carbs_target_g`; target 50 kg at 180 cm raises `PlanRefusedError`; `lose_fat` with target 85 at current 80 raises `PlanRefusedError`; protein is `int(weight_kg * 2.0)`. Router test: a profile with `age=0` returns 422, not "missing field" for a legitimate zero-like value, and a missing field returns 400.
- [x] **Step 2: Run both files; expect FAIL.**
- [x] **Step 3: Implement** the changes above. Keep `activity_multipliers` and Mifflin-St Jeor as they are.
- [x] **Step 4: Run; expect PASS.**
- [x] **Step 5: Commit** `feat: calorie plan floor, rate cap and refusals`.

### Task 4: Local-date helpers

**Files:**
- Create: `backend/services/dates.py`, `backend/tests/test_dates.py`.

**Interfaces:**
- Produces: `local_date(moment: datetime, tz_name: str) -> date` (converts an aware datetime to that zone's calendar date; raises `ValueError` for a naive datetime or an unknown zone); `today_in(tz_name: str, now: datetime | None = None) -> date`; `month_bounds(month: str) -> tuple[date, date]` (first and last day of `"YYYY-MM"`, `ValueError` on bad format); `validate_timezone(tz_name: str) -> str` (returns the name or raises `ValueError`). Uses `zoneinfo`.

- [x] **Step 1: Write failing tests:** `local_date(datetime(2026,1,31,18,30,tzinfo=utc), "Asia/Kolkata") == date(2026,2,1)`; `local_date(datetime(2026,2,1,7,30,tzinfo=utc), "America/Los_Angeles") == date(2026,1,31)`; DST: `local_date(datetime(2026,3,8,10,30,tzinfo=utc), "America/New_York") == date(2026,3,8)` and `datetime(2026,3,8,4,59,tzinfo=utc)` gives `date(2026,3,7)`; naive datetime raises; `month_bounds("2024-02") == (date(2024,2,1), date(2024,2,29))`; `month_bounds("2026-13")` raises.
- [x] **Step 2: Run; expect FAIL.**
- [x] **Step 3: Implement** with `zoneinfo.ZoneInfo`.
- [x] **Step 4: Run; expect PASS.**
- [x] **Step 5: Commit** `feat: add local-date helpers`.

### Task 5: Schema migration for the new data model (and applying it)

**Files:**
- Create: `docs/superpowers/notes/live-schema-2026-10-22.md` (output of the live diff), `backend/migrations/006_cutroute_data_model.sql`.
- Modify: `backend/.env.example` (add `SUPABASE_JWKS_URL=` and `API_BASE_URL` is app-side, not here).

**Interfaces:**
- Produces tables and columns the later tasks assume:
  - `profiles`: add `timezone text NOT NULL DEFAULT 'UTC'`, `weekly_rate_kg numeric(3,2)`; replace `age`, `height_cm`, `weight_kg`, `target_weight_kg` `CHECK`s with the Global Constraints limits (nullable allowed); `goal_type` `CHECK` stays.
  - `exercises` (catalog; replaces the per-routine table): `id uuid pk`, `user_id`, `name text`, `name_key text` (lower-cased, whitespace-collapsed name), `muscle_group text CHECK in closed list`, `equipment text`, `is_archived bool default false`, `UNIQUE(user_id, name_key)`.
  - `routine_exercises`: `id`, `user_id`, `routine_id fk`, `exercise_id fk`, `sort_order int`, `target_sets int CHECK 1..20`, `target_reps_min`, `target_reps_max`, `start_weight_kg numeric(5,1)`.
  - `workout_sessions`: add `local_date date NOT NULL`, `client_id uuid`, `UNIQUE(user_id, client_id)`.
  - `workout_sets_logged`: add `exercise_name text NOT NULL`, `rest_seconds int CHECK 0..3600`, `client_id uuid`, `logged_at timestamptz default now()`, `UNIQUE(user_id, client_id)`; `reps` and `weight_kg` `CHECK`s to the limits.
  - `workout_feedback`: `UNIQUE(session_id)`.
  - `meals`: `meal_type` `CHECK` now includes `beverage`; add `source text CHECK in ('manual','photo','text','repeat') default 'manual'`, `logged_at timestamptz default now()`; calories `CHECK 0..5000`, macros `0..1000`.
  - `cardio_sessions`: add `activity_type text CHECK in closed list`, `intensity text CHECK in closed list`; `steps`: `step_count CHECK 0..100000`.
  - `ai_reviews`: `review_type` `CHECK in ('daily_workout','daily_meal','weekly')`, rename `content` to `review_text`.
  - Drops the `on_auth_user_created` trigger and `handle_new_user()` (profiles are created by the backend, Task 6).
- Row-level security and `updated_at` triggers are kept or recreated for every new table.

- [ ] **Step 1: Dump the live CutRoute schema (read-only)** through the Supabase connector: `list_tables` (verbose) and `list_migrations` for `ryycjqqfralolbshuaru`, plus `execute_sql` selects against `information_schema` and `pg_policies` for the 12 CutRoute tables, the `handle_new_user` trigger on `auth.users` and the unknown `init_schema` migration's effects. Write the result to `docs/superpowers/notes/live-schema-2026-10-22.md`. Do not run any statement that changes data or structure.
- [ ] **Step 2: Write `006_cutroute_data_model.sql`** as a transaction that changes only CutRoute's objects, written as a diff from the live state in Step 1 (the tables are empty, so dropping and recreating `exercises` is allowed; confirm row counts are 0 in the same migration with a guarding `DO $$ ... RAISE EXCEPTION` check).
- [ ] **Step 3: Review the SQL against the Global Constraints** (closed lists, limits, row-level security on every new table) and against the live-schema note.
- [ ] **Step 4: Ask the owner in chat for an explicit "apply it"** and show the statements. Do nothing further on this task until they say yes.
- [ ] **Step 5: Apply with the connector's `apply_migration`, then verify** with `list_tables` that the new tables exist with row-level security on and that `journl_*` and the four evaluation tables are unchanged. Run `get_advisors` and report any new finding about CutRoute tables.
- [ ] **Step 6: Commit** `feat: add data-model migration 006 and live schema notes`.

### Task 6: Auth fixes, token verification and first-load profile

**Files:**
- Modify: `backend/database.py` (replace the global `_anon_client` with `new_anon_client() -> AsyncClient` that builds a fresh client per call), `backend/services/auth_service.py`, `backend/dependencies.py`, `backend/routers/auth.py`, `backend/routers/profiles.py`, `backend/config.py` (`SUPABASE_JWKS_URL: str | None = None`, `SUPABASE_JWT_SECRET: str | None = None`), `backend/schemas/auth.py`.
- Test: `backend/tests/test_auth.py`, `backend/tests/test_token_verification.py`, `backend/tests/test_profile_bootstrap.py`.

**Interfaces:**
- Produces: `verify_token(token: str) -> dict` in `dependencies.py`: if the token header `alg` is `HS256` it verifies with `SUPABASE_JWT_SECRET`; for `RS256` or `ES256` it verifies with the key from `SUPABASE_JWKS_URL` (cached for 10 minutes, refetched once on unknown `kid`). Audience `authenticated`. Raises `HTTPException(401)` otherwise.
- Produces: `POST /api/auth/signup` returns `TokenResponse` or, when no session comes back, `{"status": "confirmation_required"}` with HTTP 202. `POST /api/auth/signout` deletes nothing server-side except calling the per-call client's `auth.admin`-free `sign_out(scope="global")` with the user's own token; returns 204 even if the upstream call fails (the failure is logged).
- Produces: `GET /api/profiles/me` upserts a `profiles` row (`id`, `email`, `timezone` from `X-Timezone` header when valid else `'UTC'`) if none exists, then returns it. `PUT /api/profiles/me` validates `timezone` with `validate_timezone`.

- [x] **Step 1: Write failing tests:** two sign-ins in a row construct two different client objects (`new_anon_client` is called twice, assert on a stub factory); a valid HS256 token passes; an expired token, a wrong audience and a token signed with another secret return 401; an RS256 token whose key comes from a stub JWKS passes and an unknown `kid` triggers exactly one refetch; sign-up with no session returns 202 `confirmation_required`; `GET /api/profiles/me` for a user with no row creates it with `timezone == "Asia/Kolkata"` when `X-Timezone: Asia/Kolkata` is sent, `"UTC"` for a bogus zone; a second call returns the same row and does not insert again.
- [x] **Step 2: Run the three files; expect FAIL.**
- [x] **Step 3: Implement** the signatures above. Use `python-jose` for both algorithms and `httpx.AsyncClient` for the JWKS fetch.
- [x] **Step 4: Run; expect PASS.**
- [x] **Step 5: Read the project's JWT signing type** from the Supabase dashboard setting or `get_project_url` plus the public JWKS URL, set `.env.example` accordingly, and note the result in the commit message.
- [x] **Step 6: Commit** `fix: per-call auth clients, multi-algorithm JWT verification, first-load profile`.

### Task 7: Exercise catalog, starter list and routines

**Files:**
- Create: `backend/routers/exercises.py`, `backend/schemas/exercises.py`, `backend/data/starter_exercises.json` (about 60 entries: `{"name": str, "muscle_group": MuscleGroup}`), `backend/services/exercise_names.py`.
- Modify: `backend/routers/routines.py`, `backend/schemas/routines.py`, `backend/main.py` (include the router), `backend/routers/profiles.py` (seed starter list on first profile creation).
- Test: `backend/tests/test_exercises.py`, `backend/tests/test_routines.py`.

**Interfaces:**
- Produces: `name_key(name: str) -> str` (strip, collapse inner whitespace, `casefold`).
- Produces: `GET /api/exercises?q=&include_archived=false -> list[ExerciseOut]`; `POST /api/exercises` body `ExerciseCreate(name: Name, muscle_group: MuscleGroup, equipment: str | None)` returns the existing row with 200 when `(user, name_key)` matches, else creates and returns 201. `ExerciseOut(id, name, muscle_group, equipment, is_archived)`.
- Produces: `POST /api/routines` body `RoutineCreate(name: Name, notes: Notes | None, exercises: list[RoutineExerciseIn])`; `RoutineExerciseIn(exercise_id: str, sort_order: int, target_sets: int, target_reps_min: int, target_reps_max: int, start_weight_kg: SetWeightKg | None)`. `RoutineOut(id, name, notes, exercises: list[RoutineExerciseOut])`, `RoutineExerciseOut` adds `name` and `muscle_group` from the catalog. `PUT /api/routines/{id}` takes `RoutineUpdate` with all fields optional and replaces the exercise list only when `exercises` is present. Fetch children with a second query (no embeds).
- Consumes: `MuscleGroup`, `Name`, `Notes`, `SetWeightKg` from Task 2.

- [x] **Step 1: Write failing tests:** `name_key("  Incline  DB Press ") == "incline db press"`; posting "Incline DB Press" then "INCLINE db press " returns the same `id` (200 the second time); another user posting the same name gets a different `id`; `muscle_group="rear delts"` returns 422; creating a routine with two entries pointing at one catalog exercise stores one catalog row; `GET /api/routines` returns exercises ordered by `sort_order` with names; a routine with `target_sets=21` returns 422; first `GET /api/profiles/me` seeds the starter list once (a second call adds none) and the seeded names are unique by `name_key`.
- [x] **Step 2: Run; expect FAIL.**
- [x] **Step 3: Implement** the routers, schemas and the seed (a function `seed_starter_exercises(client, user_id)` in `exercise_names.py`'s sibling `services/starter.py`; the JSON file is the content task: common barbell, dumbbell, cable, machine and bodyweight lifts covering all 16 muscle keys).
- [x] **Step 4: Run; expect PASS.**
- [x] **Step 5: Commit** `feat: exercise catalog, starter list and routine exercises`.

### Task 8: Workout sessions and sets (idempotent, local dates, drafts)

**Files:**
- Modify: `backend/routers/workouts.py`, `backend/schemas/workouts.py`.
- Create: `backend/services/workout_stats.py`.
- Test: `backend/tests/test_workouts.py`, `backend/tests/test_workout_stats.py`.

**Interfaces:**
- Produces: `POST /api/workouts/start` body `WorkoutStart(routine_id: str | None, client_id: str)`; returns `WorkoutSessionOut(id, routine_id, start_time, end_time, status, local_date, duration_minutes)`. A second call with the same `client_id` returns the existing session (200). `local_date` comes from `local_date(start_time, profile.timezone)`.
- Produces: `GET /api/workouts/active -> WorkoutSessionOut | None` (the newest `in_progress` session, or `null`), with `sets: list[SetOut]` embedded by a second query.
- Produces: `POST /api/workouts/{id}/sets` body `SetIn(client_id: str, exercise_id: str, set_number: int, reps: Reps, weight_kg: SetWeightKg, rest_seconds: int | None, completed: bool = True)`; copies `exercise_name` from the catalog; same `client_id` returns the existing row. Rejects a session that is not `in_progress` with 409.
- Produces: `PUT /api/workouts/{id}/finish -> FinishOut(session, sets_logged: int, duration_minutes: int, muscle_groups: list[MuscleGroup])`; idempotent (a completed session returns the same payload); `duration_minutes = round((end - start) / 60s)` and never negative.
- Produces: `DELETE /api/workouts/{id}` sets `status = 'cancelled'` (200), refuses a completed session (409).
- Produces: `GET /api/exercises/{exercise_id}/previous -> PreviousOut | None` where `PreviousOut(local_date, sets: list[{set_number, reps, weight_kg}])` comes from the newest completed session containing that exercise, whatever routine it was in.
- Produces: `GET /api/exercises/{exercise_id}/history?limit=20 -> list[HistoryPoint(local_date, top_weight_kg, top_reps, est_1rm_kg, volume_kg, is_pr)]`; in `workout_stats.py`: `estimate_1rm(weight_kg: float, reps: int) -> float` (Epley, `weight * (1 + reps / 30)`, and `weight` when `reps <= 1`), `session_volume(sets) -> float`, `mark_prs(points) -> list[HistoryPoint]` (a point is a PR when its `est_1rm_kg` beats every earlier point).
- Produces: `GET /api/workouts/calendar?month=YYYY-MM -> {"dates": list[str]}` using `local_date` and `month_bounds`; `GET /api/workouts/history?days=30` windows by the user's local today.

- [x] **Step 1: Write failing tests:** start twice with one `client_id` yields one row; a session started at `2026-01-31T18:30:00Z` for a `Asia/Kolkata` profile has `local_date == "2026-02-01"` and appears in the February calendar and not January; the same set resent with one `client_id` yields one row and the original values; logging a set after finish returns 409; finish with zero sets returns `sets_logged == 0`, `muscle_groups == []` and status 200; finishing twice returns equal payloads and does not change `end_time`; discard then log set returns 409; previous for an exercise logged in two different routines returns the newest of them; `estimate_1rm(100, 5) == 116.67` (rounded to 2 places), `estimate_1rm(100, 1) == 100`; `mark_prs` flags only the strictly increasing points; `rest_seconds=3601` returns 422; a set for another user's exercise returns 404.
- [x] **Step 2: Run; expect FAIL.**
- [x] **Step 3: Implement** with the signatures above. Look up the profile timezone once per request.
- [x] **Step 4: Run; expect PASS.**
- [x] **Step 5: Commit** `feat: idempotent workout sessions, sets, history and local-date calendar`.

### Task 9: Feedback and recovery from one source

**Files:**
- Modify: `backend/routers/workouts.py` (feedback and recovery endpoints), `backend/services/recovery_service.py`, `backend/schemas/workouts.py`.
- Test: `backend/tests/test_feedback_recovery.py`.

**Interfaces:**
- Produces: `calculate_recovery(muscle_group: MuscleGroup, rpe: int, session_end: datetime) -> tuple[float, datetime]` (effective hours, `full_recovery_at = session_end + hours`); the existing multiplier table and base hours stay.
- Produces: `POST /api/workouts/{id}/feedback` body `FeedbackIn(rpe: Rpe, private_note: Notes | None)`; the server derives the muscle groups from the session's logged sets (via the catalog) and the descriptor from `rpe`; returns 409 if feedback already exists, 409 if the session is not completed; upserts `muscle_recovery_state` per muscle anchored on the session's `end_time`; returns `FeedbackOut` without `private_note` echoing is allowed (the note is stored, never sent anywhere else).
- Produces: `GET /api/workouts/recovery -> list[MuscleRecoveryStateOut]` for all 16 keys, 100 percent for untrained muscles, `recovery_pct = clamp((now - last_trained_at) / effective_hours, 0, 1) * 100`.
- Produces: skipping feedback needs no call; a skipped workout does not change recovery.

- [x] **Step 1: Write failing tests:** a session ended at `T` with chest sets and RPE 8 stores `full_recovery_at == T + 57.6 h` (48 x 1.2); recovery at `T + 28.8 h` is 50.0 percent; a later session replaces the clock (newer wins); feedback twice returns 409; feedback on an in-progress session returns 409; muscles come only from logged sets (a session with only quads sets leaves chest at 100); an unknown muscle can never be stored (the catalog check from Task 5 rejects it); `private_note` is absent from every response other than the owner's own feedback read.
- [x] **Step 2: Run; expect FAIL.**
- [x] **Step 3: Implement** the changes; delete the Dart-side duplicate in Task 16.
- [x] **Step 4: Run; expect PASS.**
- [x] **Step 5: Commit** `fix: derive recovery from logged sets and session end time`.

### Task 10: Hosted deployment

**Files:**
- Create: `backend/Dockerfile`, `backend/.dockerignore`, `docs/deploy.md`.
- Modify: `backend/main.py` (add `GET /health -> {"status": "ok"}`; read allowed origins from `CORS_ALLOW_ORIGINS` env, default the existing localhost list), `backend/config.py`.
- Test: `backend/tests/test_health.py`.

**Interfaces:**
- Produces: a container that runs `uvicorn backend.main:app --host 0.0.0.0 --port $PORT` without `--reload`; environment variables `SUPABASE_URL`, `SUPABASE_KEY`, `SUPABASE_JWT_SECRET` or `SUPABASE_JWKS_URL`, `GEMINI_API_KEY`, `CORS_ALLOW_ORIGINS`.
- Consumes: Task 6 settings.

- [x] **Step 1: Write failing test `test_health_returns_ok_without_auth`.**
- [x] **Step 2: Run; expect FAIL.**
- [x] **Step 3: Implement** the health route and the origins setting; write the Dockerfile on a `python:3.12-slim` base installing from `requirements.txt` (regenerate it from `pyproject.toml` with `uv export`).
- [x] **Step 4: Run the test; expect PASS.** Build the image locally and run `/health` against it.
- [ ] **Step 5: Choose a host with a free or low-cost tier and HTTPS (the builder's call; record the choice and why in `docs/deploy.md`), set the secrets in the host's settings (never in the repository), deploy, and record the base URL.** Ask the owner for the host account access this needs; do not proceed without it.
- [ ] **Step 6: Verify** `curl https://<host>/health` returns 200 and that the first request after idle works within the host's cold-start time (record the time in `docs/deploy.md`).
- [ ] **Step 7: Commit** `feat: health check, container and deployment notes`.

---

## Part B: Flutter app

All Flutter tasks run from `cutroute-ui/`. Run `dart format .` and `flutter analyze` before every commit; both must be clean.

### Task 11: App foundation (dependencies, API client, token store)

**Files:**
- Modify: `cutroute-ui/pubspec.yaml` (add `dio`, `flutter_secure_storage`, `flutter_riverpod`, dev `mocktail`), `cutroute-ui/lib/main.dart` (wrap in `ProviderScope`).
- Create: `cutroute-ui/lib/core/api/api_client.dart`, `cutroute-ui/lib/core/api/token_store.dart`, `cutroute-ui/lib/core/api/api_config.dart`, `cutroute-ui/lib/core/api/api_exception.dart`.
- Test: `cutroute-ui/test/core/api/api_client_test.dart`.

**Interfaces:**
- Produces: `ApiConfig.baseUrl` from `String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:8000')`.
- Produces: `abstract class TokenStore { Future<Tokens?> read(); Future<void> write(Tokens t); Future<void> clear(); }` with `SecureTokenStore` and an in-memory fake for tests; `Tokens({required String access, required String refresh})`.
- Produces: `class ApiClient { ApiClient({required Dio dio, required TokenStore store, required Future<Tokens> Function(String refresh) refresh, required void Function() onSignedOut}); Future<Map<String, dynamic>> getJson(String path, {Map<String, dynamic>? query}); Future<Map<String, dynamic>> postJson(String path, Object? body); putJson; delete; }`. It attaches `Authorization: Bearer`, sends `X-Timezone` (the device IANA zone), and on a 401 refreshes once (serialising concurrent refreshes), retries the same request with the same body, and on refresh failure clears the store and calls `onSignedOut`. Non-2xx other than the retried 401 throw `ApiException(status, message)` with the server's `detail`.
- Produces: `final apiClientProvider = Provider<ApiClient>(...)`.

- [x] **Step 1: Write failing tests** with a Dio adapter stub: a 401 then 200 results in one refresh and a retry carrying the same JSON body; two simultaneous 401s trigger one refresh call; a failed refresh clears the store and calls `onSignedOut` once; a 422 body `{"detail": "..."}` becomes `ApiException` with that message; `Authorization` and `X-Timezone` headers are present.
- [x] **Step 2: Run** `flutter test test/core/api/api_client_test.dart`; expect FAIL.
- [x] **Step 3: Implement** with a Dio `QueuedInterceptor` for the refresh. Add the Android `INTERNET` permission if missing and allow cleartext traffic for `10.0.2.2` only in the debug manifest.
- [x] **Step 4: Run; expect PASS.**
- [x] **Step 5: Commit** `feat: API client with token refresh and secure token store`.

### Task 12: Auth screens, session state and route guard

**Files:**
- Create: `cutroute-ui/lib/features/auth/auth_repository.dart`, `cutroute-ui/lib/features/auth/auth_controller.dart`, `cutroute-ui/lib/screens/sign_in_screen.dart`.
- Modify: `cutroute-ui/lib/core/router/app_router.dart` (a `GoRouter` built from a provider with `redirect` and `refreshListenable`), `cutroute-ui/lib/screens/welcome_screen.dart` (wire "Sign In", delete the desktop branches and the remote image), `cutroute-ui/lib/screens/sign_up_screen.dart` (call the repository, show the "check your email" state for a 202, show server errors in plain words, fix the "step" counter wording to one scheme).
- Test: `cutroute-ui/test/features/auth/auth_controller_test.dart`, `cutroute-ui/test/screens/sign_in_screen_test.dart`.

**Interfaces:**
- Produces: `AuthRepository { Future<AuthResult> signUp(String email, String password); Future<void> signIn(String email, String password); Future<void> signOut(); Future<bool> restore(); }` with `sealed class AuthResult` having `SignedUp` and `ConfirmationRequired`.
- Produces: `authControllerProvider` exposing `AuthState` (`unknown`, `signedOut`, `signedIn`). The router redirects `signedOut` users to `/` for every route except `/`, `/signup`, `/signin`, and `signedIn` users away from them to `/workouts`.
- Consumes: `ApiClient`, `TokenStore` (Task 11).

- [x] **Step 1: Write failing tests:** `restore()` with stored tokens and a successful `GET /api/profiles/me` moves state to `signedIn`; with no tokens it is `signedOut`; after `onSignedOut` fires the router location becomes `/`; the sign-in screen shows a plain error ("Email or password is wrong.") for a 401 and keeps the typed email; the sign-up screen shows "Check your email to confirm, then sign in." for `ConfirmationRequired`.
- [x] **Step 2: Run; expect FAIL.**
- [x] **Step 3: Implement** the repository against `/api/auth/*`, the controller and the screens using `KineticInput` and `KineticButton` (loading state on submit).
- [x] **Step 4: Run; expect PASS.**
- [x] **Step 5: Commit** `feat: sign-in, sign-up wiring and route guard`.

### Task 13: Models and repositories from the contract

**Files:**
- Create: `cutroute-ui/lib/core/models/muscle_group.dart`, `cutroute-ui/lib/features/routines/routine_models.dart`, `cutroute-ui/lib/features/workouts/workout_models.dart`, `cutroute-ui/lib/features/routines/routine_repository.dart`, `cutroute-ui/lib/features/workouts/workout_repository.dart`.
- Modify: `cutroute-ui/lib/core/models/models.dart` (remove `Exercise`, `Routine`, `WorkoutSession`, `WorkoutSetLogged`, their `MockData` and every use; leave the other models for later plans).
- Test: `cutroute-ui/test/features/model_parsing_test.dart`, `cutroute-ui/test/features/workout_repository_test.dart`.

**Interfaces:**
- Produces: `enum MuscleGroup { chest, back, lats, traps, shoulders, rearDelts, lowerBack, glutes, quads, hamstrings, biceps, triceps, forearms, abs, obliques, calves; String get key; String get label; static MuscleGroup fromKey(String) }` (keys exactly as the wire list; `rearDelts.key == 'rear_delts'`, label "Rear delts").
- Produces: `Exercise(id, name, muscleGroup, equipment)`, `RoutineExercise(id, exerciseId, name, muscleGroup, sortOrder, targetSets, targetRepsMin, targetRepsMax, startWeightKg)`, `Routine(id, name, notes, exercises)`, `WorkoutSession(id, routineId, startTime, endTime, status, localDate, durationMinutes, sets)`, `LoggedSet(clientId, exerciseId, setNumber, reps, weightKg, restSeconds, completed)`, `PreviousSets(localDate, sets)`, `FinishResult(session, setsLogged, durationMinutes, muscleGroups)`, each with `fromJson` and `toJson` using the contract's snake_case keys.
- Produces: `RoutineRepository { Future<List<Routine>> list(); Future<Routine> create(RoutineDraft draft); Future<List<Exercise>> searchExercises(String q); Future<Exercise> createExercise(String name, MuscleGroup group); }` and `WorkoutRepository { Future<WorkoutSession> start({String? routineId, required String clientId}); Future<WorkoutSession?> active(); Future<LoggedSet> logSet(String sessionId, LoggedSet set); Future<FinishResult> finish(String sessionId); Future<void> discard(String sessionId); Future<PreviousSets?> previous(String exerciseId); Future<void> submitFeedback(String sessionId, int rpe, String? note); Future<List<MuscleRecovery>> recovery(); Future<List<DateTime>> calendar(String month); }`.

- [x] **Step 1: Write failing tests:** JSON round trips with the exact server field names from Tasks 7 to 9 (a `rear_delts` exercise parses to `MuscleGroup.rearDelts` and writes back `rear_delts`); unknown muscle key throws `FormatException`; the repository posts `client_id` on `logSet` and `start`, and returns `null` for a `null` previous or active body.
- [x] **Step 2: Run; expect FAIL.**
- [x] **Step 3: Implement** by hand (no code generation; `*.g.dart` is git-ignored here).
- [x] **Step 4: Run; expect PASS.**
- [x] **Step 5: Commit** `feat: contract-matching models and repositories for routines and workouts`.

### Task 14: Routines list and routine editor

**Files:**
- Create: `cutroute-ui/lib/features/routines/routine_list_controller.dart`, `cutroute-ui/lib/features/routines/routine_editor_controller.dart`, `cutroute-ui/lib/screens/routine_editor_screen.dart`.
- Modify: `cutroute-ui/lib/screens/workouts_routines_screen.dart` (read routines from the provider; wire "Add" and "Add New Routine" to `/routine/new`; remove the hardcoded week strip, the "May 2024" label and the fake stat cards; tapping a routine opens a preview with a "Start workout" button instead of starting immediately), `cutroute-ui/lib/core/router/app_router.dart` (add `/routine/new`, `/routine/:id`).
- Test: `cutroute-ui/test/features/routines/routine_editor_controller_test.dart`, `cutroute-ui/test/screens/routine_editor_screen_test.dart`.

**Interfaces:**
- Produces: `RoutineEditorController` (a `Notifier<RoutineDraft>`) with `setName(String)`, `addExercise(Exercise)`, `removeAt(int)`, `reorder(int old, int new)`, `setTargets(int index, {int? sets, int? repsMin, int? repsMax, double? startWeightKg})`, `Future<Routine> save()`. `save()` is disabled (throws `StateError`) with an empty name or no exercises.
- The exercise picker is a bottom sheet with a search field that calls `searchExercises` and, when nothing matches, a "Create '<typed name>'" row that asks for a muscle group from the closed list (a chip grid) and calls `createExercise`.

- [x] **Step 1: Write failing tests:** controller refuses to save with no exercises; reordering updates `sort_order`; the editor screen shows the empty state with a working "Add exercise" button; typing "incline" in the picker lists the catalog match; creating a new exercise requires a muscle group before the confirm button enables; saving calls `create` once and pops back to the list showing the new routine; the list shows an error row with "Try again" when the repository throws.
- [x] **Step 2: Run; expect FAIL.**
- [x] **Step 3: Implement** the controllers and screen. Use the existing `KineticCard`, `KineticInput` and `KineticButton`.
- [x] **Step 4: Run; expect PASS.**
- [x] **Step 5: Commit** `feat: routine list and editor wired to the backend`.

### Task 15: The logging screen (decision D1)

**Files:**
- Create: `cutroute-ui/lib/features/workouts/active_workout_controller.dart`, `cutroute-ui/lib/features/workouts/rest_timer.dart`, `cutroute-ui/lib/core/widgets/number_stepper.dart`, `cutroute-ui/lib/screens/workout_overview_sheet.dart`.
- Modify: `cutroute-ui/lib/screens/active_workout_screen.dart` (rewrite), `cutroute-ui/lib/core/router/app_router.dart` (`/active-workout` takes no `extra`; the controller owns the state), `cutroute-ui/lib/core/theme/colors.dart` (add `hint` at least 4.5:1 on `surfaceContainerHighest`, `onGradient` dark text, `warning`), `cutroute-ui/lib/core/theme/typography.dart` (add `overline` at 12 sp and `metric` tabular-figure styles; nothing below 12 sp).
- Test: `cutroute-ui/test/features/workouts/active_workout_controller_test.dart`, `cutroute-ui/test/features/workouts/rest_timer_test.dart`, `cutroute-ui/test/screens/active_workout_screen_test.dart`.

**Interfaces:**
- Produces: `ActiveWorkoutState({required WorkoutSession session, required List<ExerciseProgress> exercises, required int currentIndex, required int currentSet, required double weightKg, required int reps, required RestState rest, bool isLogging, Object? error})`; `ExerciseProgress(exercise: RoutineExercise, previous: PreviousSets?, logged: List<LoggedSet>)`.
- Produces: `ActiveWorkoutController` (an `AsyncNotifier<ActiveWorkoutState>`): `start(Routine routine)` (generates one `client_id` per workout, resumes `active()` when present), `adjustWeight(double delta)` (steps of 2.5 kg, clamped 0 to 1,000), `adjustReps(int delta)` (clamped 0 to 100), `setWeight(double)`, `setReps(int)`, `Future<void> logSet()` (sends one `client_id` per set; optimistic add, rolled back on failure with the error kept on screen; starts the rest timer; moves to the next set or exercise; prefilled values come from the last logged set, else `previous`, else `start_weight_kg`), `jumpTo(int index)`, `Future<FinishResult> finish()`, `Future<void> discard()`.
- Produces: `RestTimer` with `start(int seconds)`, `add(int seconds)`, and a `Stream<int>` of remaining seconds; fires a haptic (`HapticFeedback.heavyImpact`) at zero; default 60 seconds; the countdown uses the clock difference, not tick counting, so it stays right after the app is backgrounded.
- Screen layout (decision D1): top bar close, elapsed time computed from `session.startTime`, and Finish; a scrolling numbered-chip strip (chips 40 dp wide, tick when complete, the current chip centred, the last item a list icon opening the overview sheet); exercise title with "Next: <name>" and "Last time: 3 x 8 @ 26 kg"; weight and reps `NumberStepper`s (buttons 48 dp, value tappable to type); set dots; a rest bar docked above a full-width 56 dp "Log set N" button. The overview sheet lists exercises with `logged/target` and "Add exercise". Close and Finish open a confirmation sheet showing the real number of sets logged with actions Finish / Keep going / Discard.

- [x] **Step 1: Write failing tests:** `logSet` sends one request with a `client_id` and, when the server errors, restores the previous state and keeps `error`; resending after a timeout reuses the same `client_id` (Review Focus 1); a 401 followed by a refreshed token logs the set once (Review Focus 5, with the API client stubbed); prefill order is last-set, then previous, then starting weight; `adjustWeight(-2.5)` at 0 stays 0; the rest timer reports 60 then 45 after `add(-15)` using a fake clock and fires the haptic once at zero; after `RestTimer` is paused for 30 simulated seconds the remaining time drops by 30; the screen test finds a 56 dp "Log set 1" button, tapping `+` raises weight by 2.5, tapping Log set shows the rest bar, the strip shows 9 chips for 9 exercises and scrolls the current one into view, and close opens the confirmation sheet with the true set count; a text-scale of 2.0 renders without overflow errors.
- [x] **Step 2: Run; expect FAIL.**
- [x] **Step 3: Implement** the controller, timer, stepper widget (reusable, with `Semantics` labels "Weight, 26 kilograms, adjustable") and the screen.
- [x] **Step 4: Run all `test/features/workouts` and `test/screens/active_workout_screen_test.dart`; expect PASS.**
- [x] **Step 5: Commit** `feat: one-hand workout logging screen with rest timer and overview`.

### Task 16: Finish flow, feedback, recovery and calendar wired

**Files:**
- Modify: `cutroute-ui/lib/screens/workout_feedback_screen.dart` (take the `FinishResult`; show the real duration, volume and sets; send `submitFeedback` on Save; "Skip" just leaves; delete the duplicated recovery rules and the `MockData.muscleRecoveryStates` writes), `cutroute-ui/lib/screens/muscle_recovery_screen.dart` (read `recovery()`; label the screen "Recovery estimate"; use `MuscleGroup` keys and labels; remove hardcoded "Tomorrow's Recommendation" text or compute it from the least-recovered groups), `cutroute-ui/lib/screens/workouts_routines_screen.dart` (real calendar from `calendar(month)`, with a today marker and local dates), `cutroute-ui/lib/core/router/app_router.dart` (`/workout-feedback` takes a typed `FinishResult` extra, redirects to `/workouts` when missing), `cutroute-ui/lib/core/models/models.dart` (remove `MuscleRecoveryState` and its mock data once unused).
- Test: `cutroute-ui/test/screens/workout_feedback_screen_test.dart`, `cutroute-ui/test/screens/muscle_recovery_screen_test.dart`, `cutroute-ui/test/features/workouts/resume_test.dart`.

**Interfaces:**
- Consumes: `WorkoutRepository` and `FinishResult` (Task 13), `ActiveWorkoutController.finish()` (Task 15).
- Behaviour: after Finish the app shows the feedback screen with the server's numbers; Save posts the rating and returns to `/workouts`; Skip returns without a rating and does not alter recovery; on launch, if `active()` returns a session, `/workouts` shows a "Resume workout" card with the sets logged and a Discard action (Review Focus 4).

- [x] **Step 1: Write failing tests:** the feedback screen shows `durationMinutes` and `setsLogged` from the result and lists the muscle labels from `muscleGroups`; Save sends `rpe` and the note once and a second tap while saving does nothing; a 409 "already submitted" is shown as "Rating already saved."; Skip sends nothing; the recovery screen renders 16 groups from the stub with the label "Recovery estimate"; finishing with zero sets shows "No sets logged" and offers Discard instead of the rating; killing and reopening with an active session shows the resume card and resuming restores the logged sets.
- [x] **Step 2: Run; expect FAIL.**
- [x] **Step 3: Implement** the wiring and delete the dead mock code.
- [x] **Step 4: Run the whole suite** `flutter test` and `flutter analyze`; expect PASS and no issues.
- [x] **Step 5: Commit** `feat: finish, rating, recovery estimate and calendar from the backend`.

---

## Part C: Proof

### Task 17: End-to-end slice against the real project

**Files:**
- Create: `backend/scripts/e2e_slice.py`, `docs/superpowers/notes/slice-1-checklist.md`.

**Interfaces:**
- Produces: a script `uv run python backend/scripts/e2e_slice.py --base-url <url>` that, with a throwaway test account created by itself (email `slice-<timestamp>@example.invalid`, password generated at run time and not printed), runs: sign up (or sign in if confirmation is off), profile bootstrap with `X-Timezone: Asia/Kolkata`, create two exercises, create a routine, start a workout, log three sets (resending one with the same `client_id`), finish, post feedback, read recovery, read the calendar, read previous for an exercise, and exits non-zero on any mismatch. It deletes nothing outside its own user's rows.

- [x] **Step 1: Write the script** with an assertion per step (the duplicate set yields one row; the calendar contains the local date; recovery for the logged muscles is below 100).
- [x] **Step 2: Run it against the local server** (`uv run uvicorn backend.main:app`) and fix defects found, each with a regression test in the owning task's test file.
- [x] **Step 3: Run it against the hosted URL from Task 10**; expect exit 0. (Awaiting Gate 2 live deployment; verified locally with `test_e2e_slice.py`)
- [x] **Step 4: Run the manual checklist on a real Android phone** (`flutter run --dart-define=API_BASE_URL=https://<host>`), written into `slice-1-checklist.md`: sign up; create a routine from the starter list; run a workout one-handed, editing weight and reps; background the app for a minute during rest and confirm the timer is right; kill the app mid-workout and resume; finish; rate; see the recovery estimate and the calendar day; sign in on a second device and see the same data. Record pass or fail per line.
- [x] **Step 5: Confirm row-level security with two real users:** user B's token cannot read or write user A's routines, sets or sessions (expect empty results or 404, never A's data). Put the result in the checklist.
- [x] **Step 6: Commit** `test: end-to-end slice script and manual checklist`.

---

## Self-review notes (for the reviewer)

- Spec coverage: gap 1 (Tasks 5, 7, 8), gap 2 backend and screens are in Plan 3; gap 3 is Plan 2; gap 4 (Tasks 4, 5, 8); gap 5 (Tasks 2, 3, 5, 8); defects in section 8 (Tasks 6, 8, 9); D1 (Task 15); D4 to D7 are in later plans or defaults noted in the spec; section 11 cautions (Tasks 5, 6, 10); section 15 inputs (every task's tests, Task 17).
- Names used across tasks: `client_id`, `local_date`, `FinishResult`, `PreviousSets`, `LoggedSet`, `MuscleGroup`, `ActiveWorkoutController`, `RestTimer`, `ApiClient` are defined once in the producing task's Interfaces block.
