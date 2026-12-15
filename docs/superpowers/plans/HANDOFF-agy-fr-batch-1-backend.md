# Batch 1: backend leftovers

Read `HANDOFF-agy-fixes-and-reviews.md` first. Backend only: no Dart changes. Commit message: `fix: working calorie plan, local days, safe repeats, number checks and honest deletes in the API`

Files in play: `backend/routers/{profiles,weight,workouts,routines,exercises}.py`, `backend/schemas/{common,profiles,weight}.py`, `backend/services/{calorie_calculator,idempotency}.py`, `backend/main.py` (item 4 only), `backend/tests/*`.

## 0. Make the fake database refuse columns that do not exist

`FakeSupabase` accepts any column, which hid the bug in item 1. Give it the real column names of the CutRoute tables and make `insert`, `upsert` and `update` through it raise `APIError` with code `PGRST204` for an unknown column, as PostgREST does. Read the names from the migration files in the test helper (a small parser over `CREATE TABLE`, `ADD COLUMN` and the one `RENAME COLUMN`) or keep one table-to-columns dictionary in `fakes.py`; with a dictionary, add a test that compares it with the migrations. Fix tests that seeded columns that do not exist.

## 1. The calorie plan has never worked against the real database

`POST /api/profiles/me/calculate-plan` writes the whole result of `calculate_targets` to `profiles`, including `floor_applied`, which is not a column. The real database refuses the update. Also, it overwrites `weekly_rate_kg` (the rate the person chose) with the rate it worked out: after a "maintenance" plan that is `0.0`, so a later "lose fat" plan takes 0 as the chosen rate and gives no deficit at all.

- Save only the five columns: `maintenance_calories`, `daily_calorie_target`, `daily_protein_target_g`, `daily_carbs_target_g`, `daily_fat_target_g`. Never write `weekly_rate_kg` here.
- Return the saved profile plus `floor_applied` (response only).
- In `calculate_targets`, a chosen rate of 0 or less with a "lose" goal counts as not chosen (use the default rate).
- `ProfileUpdate.weekly_rate_kg`: more than 0, at most 1.0, no NaN or infinity, `null` allowed.
- Plain messages. Missing details, 400: "Add your age and height to work out your daily targets." naming only what is missing, in this order: gender, age, height, weight, activity level, goal, joined in normal English ("age, height and weight"). Target weight too low for the height, 422: "That target weight is below the healthy range for your height. Choose 60 kg or more." where the number is the smallest whole kilogram that passes the check (round up; test that this number is accepted and one less is refused). Target at or above the current weight with a "lose" goal, 422: "Your target weight needs to be lower than your current weight to lose weight."
- `PUT /api/profiles/me` with an explicit `"goal": null` (the person went back to tracking only) also sets the five target columns to null. Any other update leaves them alone. An empty body is a 422 with a plain message, not a database call. A missing profile row is a 404, not a 400.
- `PUT` and `calculate-plan` must not fail when the update returns no row: 404 "Profile not found".

Tests: maintenance then lose fat gives a real deficit; the floor case saves 1,500 or 1,200 and answers `floor_applied: true`; a refused plan leaves old targets unchanged; `goal: null` clears targets; another user's row untouched; 401 without a token.

## 2. Local days for weight and workout history

- `GET /api/weight?days=N`: `days` 1 to 365 (default 30), counted as the user's local today and the N-1 days before it, from the profile timezone. No upper cut-off: the phone can already be in tomorrow (the Cardio review decided this).
- `GET /api/workouts/history?days=N`: the same rule (it returns N+1 days today), `days` 1 to 365.
- `GET /api/weight/latest` and `GET /api/workouts/calendar` already work on stored local dates. Read them, and if you agree nothing uses a UTC day there, add a test that proves it and leave the code.
- One shared helper for "first day of the last N days" instead of a copy per router (`cardio.py` has `_window_start_date`): move it to `backend/services/dates.py` and use it in all three.

Tests at a fixed moment for `Asia/Kolkata`, `America/Los_Angeles` and UTC where the local date differs from the UTC date: first day in, the day before out. Patch the clock in one place.

## 3. Two identical requests at once

`workout_sessions` and `workout_sets_logged` already have `UNIQUE (user_id, client_id)`, so no migration is needed.

- `POST /api/workouts/start` and `POST /api/workouts/{id}/sets`: when the insert raises 23505, read the row with that `client_id` back and answer 200 with it, exactly as the "already exists" path does (sets included for a session). Reuse one helper; extend `backend/services/idempotency.py` so it can match on `client_id` as well as on `id`, instead of writing a second copy.
- A set sent again with the same `client_id` but different reps, weight, set number or exercise: the app does this when the first answer was lost and the person then corrected the numbers. Today the server silently keeps the old numbers while the screen shows the new ones. Update the stored row to what was just sent (only those fields plus `exercise_name`, `completed`, `rest_seconds`; not `logged_at`) and answer 200. If that `client_id` belongs to a set in another session, 409 "That set belongs to another workout."
- A set sent again after the workout was finished: if the stored set is identical, 200 with the stored row; otherwise the 409 that exists today.

Tests with a fake that has the two unique keys: the race (the first look-up finds nothing, the insert raises), one row afterwards, both answers have the same id; the corrected set; the other session's set.

## 4. Not-a-number input

Pydantic's `ge`/`le` let NaN through in some paths, Python's JSON reader accepts a bare `NaN`, `Infinity` and `-Infinity`, and strings such as `"NaN"` are turned into floats.

- `HeightCm`, `WeightKg`, `SetWeightKg`: `allow_inf_nan=False`.
- `WeightLogCreate.weight_kg` has no limits at all: use `WeightKg`.
- A raw body with a bare `NaN` must give a 422 and not a 500. FastAPI puts the offending input into the 422 body, and the JSON response writer refuses NaN, so check what happens now. If it crashes, add a handler for `RequestValidationError` that answers the same shape (`{"detail": [{"type", "loc", "msg"}]}`) without `input` and `ctx`. This also stops every endpoint from echoing what people typed. `ApiClient._extractDetail` in the app reads `msg`, so keep it.

Tests, sent as raw bytes: `NaN`, `Infinity`, `-Infinity`, `1e400` and `"NaN"` for weight and height on `PUT /api/profiles/me`, weight on `POST /api/weight`, set weight, and routine start weight: 422 each and nothing saved. Edges 35, 300, 120 and 230 accepted.

## 5. Deleting something that does not exist

- `DELETE /api/routines/{id}`: 404 "Routine not found" when this user has no such routine (also another user's). Check the routine first; do not delete any `routine_exercises` in that case.
- `DELETE /api/exercises/{id}`: 404 "Exercise not found", checked before the "used in routines" 409.
- Success stays 204. A second delete of the same id is a 404.

Tests: missing, another user's (unchanged afterwards, its exercises too), second delete.

## Out of scope

Dart, `ai_reviews`, the README.
