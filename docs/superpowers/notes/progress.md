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
| Task 11 | Added dependencies (`dio`, `flutter_secure_storage`, `flutter_riverpod`, `dev:mocktail`) to `cutroute-ui/pubspec.yaml`. Created `ApiConfig`, `ApiException`, `TokenStore` (`SecureTokenStore` & `InMemoryTokenStore`), and `ApiClient` with QueuedInterceptor (auto-refresh, concurrency deduplication, auth clear on failure, 422 extraction). Wrapped `CutRouteApp` in `ProviderScope`. Configured Android permissions and debug cleartext traffic. | `flutter test`: 7 passed; `flutter analyze`: 0 issues | Clean Red-Green TDD cycle. |
| Task 12 | Implemented `AuthRepository`, `AuthController` with `AuthState` (`unknown`, `signedOut`, `signedIn`), `SignInScreen` with 401 error handling, `SignUpScreen` with 202 `ConfirmationRequired` state, `WelcomeScreen` (desktop branches and remote image removed), and `app_router.dart` with `refreshListenable` route guarding. Wired `onSignedOut` and app restoration on startup in `CutRouteApp`. | `flutter test`: 28 passed; `flutter analyze`: 0 issues | Clean Red-Green TDD cycle. |
| Task 13 | Implemented `MuscleGroup` (16 groups), `Exercise`, `RoutineExercise`, `Routine`, `RoutineDraft`, `LoggedSet`, `WorkoutSession`, `PreviousSets`, `FinishResult`, `MuscleRecovery` matching wire contract. Implemented `RoutineRepository` and `WorkoutRepository`. Removed dead models from `models.dart`. | `flutter test`: 53 passed; `flutter analyze`: 0 issues | Clean Red-Green TDD cycle. |
| Task 14 | Implemented `RoutineListController` (`AsyncNotifier<List<Routine>>`), `RoutineEditorController` (`Notifier<RoutineDraft>`), `RoutineEditorScreen` (empty state, exercise list reordering, picker bottom sheet with live catalog search & custom exercise creator with 16 closed muscle chips), and rewritten `WorkoutsRoutinesScreen` (riverpod consumer, error state with retry, routine preview bottom sheet with "Start workout" button, `/routine/new` link). Added `/routine/new` and `/routine/:id` routes. | `flutter test`: 64 passed; `flutter analyze`: 0 issues | Clean Red-Green TDD cycle. Added `onChanged` to `KineticInput`. |
| Task 15 | Implemented `RestTimer` with clock difference & haptic trigger, `ActiveWorkoutController` (`AsyncNotifier<ActiveWorkoutState>`) with idempotent client_id retry and optimistic updates, `NumberStepper` (48 dp buttons, tap-to-type dialog, accessible semantics, responsive scaling), `WorkoutOverviewSheet` (exercise list with logged/target sets and jump-to navigation), rewritten `ActiveWorkoutScreen` (decision D1: top bar with elapsed timer and finish, scrolling numbered-chip strip, exercise title with next hint and previous stats, weight & reps steppers, set dots, docked rest bar with +/-15s and skip, 56 dp log set button, confirmation sheet with exact logged sets count). Added `hint`, `warning`, `onGradient` to `AppColors` and `overline`, `metric` to `AppTypography`. | `flutter test`: 73 passed; `flutter analyze`: 0 issues | Clean Red-Green TDD cycle. |
| Task 16 | Rewrote `workout_feedback_screen.dart` with `FinishResult`, 409 handling, discard on 0 sets. Rewrote `muscle_recovery_screen.dart` using backend `recovery()`, label "Recovery estimate", 16 `MuscleGroup`s and dynamic recommendations. Wired `workouts_routines_screen.dart` with active workout resume card (sets logged, discard action, tap to resume) and month calendar with today marker and workout dots. Guarded `/workout-feedback` route with typed `FinishResult` extra. Removed dead `MuscleRecoveryState` and mock data from `models.dart`. | `flutter test`: 80 passed; `flutter analyze`: 0 issues | Clean Red-Green TDD cycle. |
| Task 17 | Created `backend/scripts/e2e_slice.py` (CLI runner for throwaway user sign-up, profile bootstrap, 2 exercises, routine, workout start, set logging with idempotency deduplication check, finish, feedback, recovery, calendar, previous, cleanup). Created `docs/superpowers/notes/slice-1-checklist.md` (phone manual test checklist). Added automated regression test `backend/tests/test_e2e_slice.py` covering entire slice. | `pytest backend/tests -q`: 98 passed in 0.89s; `flutter test`: 80 passed in 11s | Clean Red-Green TDD cycle. |
| Fix 1 (Real IANA timezone) | Added `flutter_timezone: ^5.1.1`. Replaced `DateTime.now().timeZoneName` default in `cutroute-ui/lib/core/api/api_client.dart` with injected `timezoneProvider` (`defaultTimezoneProvider` using `FlutterTimezone.getLocalTimezone().identifier` with `UTC` fallback + `debugPrint` logging on failure) and `tokenStoreProvider`. Added tests in `cutroute-ui/test/core/api/api_client_test.dart`. | `uv --project backend run pytest backend/tests -q`: 105 passed; `flutter analyze`: 0 issues; `flutter test`: 99 passed | Checked `flutter_timezone` 5.1.1 source: `getLocalTimezone()` returns `TimezoneInfo` with `.identifier`. |
| Fix 2 (Config fails loudly) | Updated `backend/config.py` so `Settings` validates non-empty `SUPABASE_KEY` and `http(s)` `SUPABASE_URL`, and `get_settings()` catches `ValidationError` and raises `ConfigurationError` (`RuntimeError`) naming missing/invalid keys without echoing values (`from None`, field-name-only logging). Removed `settings is None` checks in `backend/database.py`, `backend/dependencies.py`, `backend/main.py`, `backend/tests/conftest.py`. Added 5 tests in `backend/tests/test_config.py`. | `uv --project backend run pytest backend/tests -q`: 110 passed | Verified zero secret/fragment leakage across message, traceback, logs, and startup subprocess output. |
| Fix 3 (Exercise picker error state) | Updated `_ExercisePickerSheetState` in `cutroute-ui/lib/screens/routine_editor_screen.dart` to surface catalog search errors (and custom-create errors) with `KineticCard`, `AppColors.error`, `Semantics(liveRegion: true)`, and a 48 dp `Try again` button matching `workouts_routines_screen.dart`, while keeping zero-match empty states distinct. Added widget tests in `cutroute-ui/test/screens/routine_editor_screen_test.dart`. | `flutter analyze`: 0 issues; `flutter test`: 101 passed | Added sequence guard (`_searchSeq`) so stale search responses cannot overwrite newer queries. |
| Fix 4 (Two-user RLS check script) | Created `backend/scripts/two_user_rls_check.py` (throwaway users A and B; tests cross-user isolation on routines, workout sessions, logged sets, and feedback across all existing endpoints; never prints tokens, passwords, or leaked bodies; `try/finally` cleanup matching `e2e_slice.py`). Created `backend/tests/test_two_user_rls_check.py` (all-blocked pass, parametrized leak detection without secret echo, exception cleanup, cleanup-failure exit code). | `uv --project backend run pytest backend/tests -q`: 119 passed; `flutter analyze`: 0 issues; `flutter test`: 101 passed | Non-existent router endpoints reported instead of invented: `GET /api/workouts/{id}`, `PUT /api/workouts/{id}`, `GET/PUT/DELETE /api/workouts/{id}/sets*`, `GET/PUT/DELETE /api/workouts/{id}/feedback`, and user-account deletion (requires `service_role`; owner confirmed reusing `e2e_slice.py` resource cleanup + signout). Script NOT run against any live backend. |

## Four Fixes Full-Suite Verification (2026-12-12)
- Backend: `uv --project backend run pytest backend/tests -q` -> **119 passed** (0 failed)
- Frontend analysis: `flutter analyze` -> **0 issues**
- Frontend tests: `flutter test` -> **101 passed** (0 failed)

## Director Review Round 1 Fixes (2026-12-12)
- **Fix 1 fix-up (item 6):** Cached `_timezoneFuture` in `ApiClient._resolveTimezone()` so `timezoneProvider` is invoked once per client; added caching test in `api_client_test.dart`.
- **Fix 2 fix-up (item 5):** Removed tautological `test_settings_is_never_none` and added direct `assert fake_secret not in combined_output` in `test_startup_import_fails_loudly_without_leaking_values`.
- **Fix 3 fix-up (item 7):** Cleared `_createError` when entering or leaving custom-exercise create mode in `routine_editor_screen.dart`; added widget test in `routine_editor_screen_test.dart`.
- **Fix 4 rework (items 1-4):** Added direct Supabase PostgREST RLS checks (`GET`/`PATCH`/`DELETE` across `routines`, `routine_exercises`, `workout_sessions`, `workout_sets_logged`, `workout_feedback` + unchanged verification as A) using `settings.SUPABASE_URL`/`SUPABASE_KEY`; removed `generate_test_jwt`, `--jwt-secret`, `--token-a`/`--token-b`; recorded and always printed throwaway emails under `Delete these throwaway auth users:` in `finally` (including 202-then-sign-in-fails); added `GET /api/exercises` and `DELETE /api/exercises/{id}` checks. Script NOT run against any live backend.
- **Full-Suite Verification after Round 1 Fixes:**
  - Backend: `uv --project backend run pytest backend/tests -q` -> **137 passed** (0 failed)
  - Frontend analysis: `flutter analyze` -> **0 issues**
  - Frontend tests: `flutter test` -> **103 passed** (0 failed)

## Task 5: Token Verifier Startup Check (2026-12-12)
- **Changes:** Updated `backend/config.py` so `SUPABASE_JWT_SECRET` and `SUPABASE_JWKS_URL` normalize blank/whitespace values to `None`, `SUPABASE_JWKS_URL` rejects non-`https` or hostless URLs by name without exposing values, and missing/blank verifier settings raise `ConfigurationError` (`Missing token verifier setting: set SUPABASE_JWT_SECRET or SUPABASE_JWKS_URL in backend/.env or the environment.`, combined with any missing/invalid `SUPABASE_URL`/`SUPABASE_KEY` errors). Added tests (a)-(f) in `backend/tests/test_config.py`. Updated `backend/.env.example` and `docs/deploy.md`.
- **Full-Suite Verification after Task 5:**
  - Backend: `uv --project backend run pytest backend/tests -q` -> **145 passed** (0 failed)
  - Frontend analysis: `flutter analyze` -> **0 issues**
  - Frontend tests: `flutter test` -> **103 passed** (0 failed)

## Part B End-of-Part Review (Flutter App)
- **Diff & Code Review Pass:**
  - `ApiClient`: QueuedInterceptor handles token refresh and retries original requests with preserved bodies. Concurrency deduplication active. 422 errors extracted to `ApiException`.
  - Auth Flow: `AuthController` state transitions clean; route guard redirects logged-out users to `/` and logged-in users to `/workouts`.
  - Wire Contract: Models (`MuscleGroup`, `Exercise`, `Routine`, `RoutineExercise`, `WorkoutSession`, `LoggedSet`, `FinishResult`, `MuscleRecovery`) match server snake_case wire fields.
  - Active Workout (Decision D1): One-handed layout, 48 dp steppers, 56 dp log set button, rest timer uses clock difference and haptic feedback at zero, overview sheet jump-to, client_id idempotency preserved across retries.
  - Workout Finish & Feedback: Server numbers displayed, 409 conflict handled gracefully, empty workout discard supported, skippable without rating.
  - Muscle Recovery: Screen labeled "Recovery estimate", 16 `MuscleGroup`s displayed, dynamic recommendation derived from least recovered muscles.
  - Calendar & Resume: Calendar matches local user dates from server; active workout resume card displayed on launch with logged sets count and discard action.
  - Accessibility & Tokens: Checked 48 dp min touch targets, contrast ratios >= 4.5:1, tabular numbers for metrics.
- **Suite Verification:** `flutter test` -> 80 passed, 0 failed; `flutter analyze` -> 0 issues.

## Part C & Whole-Branch Review
- **End-to-End Slice Verification:**
  - `backend/scripts/e2e_slice.py` covers full workout logging lifecycle with throwaway test accounts.
  - Automated slice test `backend/tests/test_e2e_slice.py` passes 100%.
  - Manual real-device verification checklist documented in `docs/superpowers/notes/slice-1-checklist.md`.
- **Global Constraints Verification:**
  - Closed lists used exclusively across Python schemas and Dart models.
  - String length and numeric bounds strictly enforced.
  - No naive datetimes; timezone conversion anchored on user's timezone.
  - No committed secrets; `.env`-less testing default verified.
  - Zero compiler warnings, zero analyze issues, clean code formatting.
- **Whole-Suite Verification:**
  - Backend: `uv run pytest backend/tests -q` -> 98 passed in 0.89s
  - Frontend: `flutter analyze` -> 0 issues
  - Frontend: `flutter test` -> 80 passed in 11s
- **Stop-and-Ask Gates Status:**
  - Gate 1: Supabase migration 006 is prepared and held for owner approval to apply to live database.
  - Gate 2: Task 10 containerization & deployment notes prepared; held for owner hosting account credentials/direction.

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

| Live RLS check (director) | Ran `backend/scripts/two_user_rls_check.py` against a local backend on the live project `ryycjqqfralolbshuaru` with owner approval (2026-12-12). | 40/40 checks blocked, exit 0 (API and direct PostgREST on routines, routine_exercises, workout_sessions, workout_sets_logged, workout_feedback) | Both throwaway auth users deleted by the director via the Supabase connector; cascades removed all their rows (verified 0 left). |

## UX fixes (2026-12)

| Batch | What changed | Analyze & Test | Surprises / Notes |
|---|---|---|---|
| Batch 1: Start workout (B1) | Wired "Start workout" and "Resume workout" in `workouts_routines_screen.dart` to `ActiveWorkoutController`; added idle (`null`), `resume`, `discardAndStart`, `retry`, conflict detection for mismatched `routineId`, and parallel `Future.wait` `previous()` with per-exercise error fallback in `active_workout_controller.dart`; added 48 dp Close button on loading, plain-language error with `Semantics(liveRegion: true)`, 48 dp "Try again" + "Back to workouts", and idle redirect to `/workouts` in `active_workout_screen.dart`; added deleted-routine card message and 3-option conflict dialog plus double-tap guard; added `test/flows/start_workout_flow_test.dart` and parallel-previous test in `active_workout_controller_test.dart`. | `flutter analyze`: 0 issues; `flutter test`: 118 passed (0 failed) | Existing `resume_test.dart` tests `routineId: null` with `"Resume workout"` + `"2 sets logged"` + `"Discard"`, so the deleted-routine message was added alongside those labels while disabling card tap-to-resume. |
