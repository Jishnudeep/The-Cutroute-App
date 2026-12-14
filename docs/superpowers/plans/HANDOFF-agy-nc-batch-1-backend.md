# Batch 1: backend for meals, cardio and steps

Read `HANDOFF-agy-nutrition-cardio.md` first. Backend only: no Dart changes in this batch. Commit message: `feat: meals, cardio and steps API with closed lists, limits and local days`

Files in play: `backend/routers/meals.py`, `backend/routers/cardio.py`, `backend/schemas/meals.py`, `backend/schemas/cardio.py`, `backend/schemas/common.py`, `backend/services/dates.py`, `backend/dependencies.py` (item 1 only), `backend/routers/workouts.py` (item 3 only), `backend/tests/*`.

## Shared

1. **401 without a token.** `get_token_payload` declares `authorization: str = Header(...)`, so a missing header gives 422, not 401. Make a missing header a 401 "Not signed in." Test every endpoint in this batch without overrides and without a header: 401.
2. `backend/schemas/common.py`: add `MealSource` (`manual`, `photo`, `text`, `repeat`) and constants plus annotated types for: meal calories 0 to 5000 (int), macro grams 0 to 1000 (float), steps 0 to 100000 (int), cardio duration 1 to 600 (int), cardio calories 0 to 5000 (int), cardio distance 0 to 500 km (float). Floats reject NaN and infinity. Reuse `MealType`, `CardioType`, `Intensity`, `Name`.
3. The user's timezone lookup is private to `workouts.py` (`_get_user_timezone`). Move it to one shared place in `backend/services/` and use it from workouts, meals and cardio. Same behaviour: the profile's timezone, `UTC` when missing or invalid.
4. `FakeUniqueViolation` in `fakes.py` must look like what the real client raises: make it a subclass of `postgrest.exceptions.APIError` with code `23505`, so routers can be tested on the real error type. Keep existing tests green. If you need several `.order()` calls, teach the fake to honour all of them, in order, the way PostgREST does.

## Meals

5. `MealCreate`: `id` (UUID, optional, made by the client), `name` (1 to 100 characters, trimmed), `calories`, `protein_g`, `carbs_g`, `fat_g` (all four required), `fiber_g` (optional), `meal_type` (required, closed list), `date`, `source` (default `manual`), `logged_at` (timezone-aware, optional; the server fills in now, UTC).
6. `POST /api/meals` returns 201 and is **idempotent on `id`**: if this user already has a meal with that id, return the stored row with 200 and change nothing. Two requests racing (the insert raises 23505) must also return the stored row with 200. If the id belongs to someone else (not visible to this user), 409. There is no `client_id` column on meals: the client's UUID is the primary key.
7. `MealUpdate` is a separate schema: every field optional, only the fields sent are changed. Updatable: name, calories, protein_g, carbs_g, fat_g, fiber_g, meal_type, date. An explicit `null` is allowed only for `fiber_g`; for any other field it is a 422. An empty body is a 422 with a plain message. `source`, `id` and `logged_at` cannot be changed.
8. `PUT` and `DELETE /api/meals/{id}`: the path id is a UUID (422 otherwise). 404 "Meal not found" when nothing matched, including another user's meal. Keep the delete success body.
9. `GET /api/meals?date=YYYY-MM-DD`: a real `date` parameter (422 when malformed), ordered by `logged_at`.
10. `GET /api/meals/recent?limit=8` (1 to 20): the user's most recently logged meals, newest first, one row per name (names compared ignoring case and whitespace; reuse the helper in `backend/services/exercise_names.py` if it fits), looking at no more than the last 200 meals. The row returned is the newest one with that name.
11. `GET /api/meals/summary?date=...`: a typed response `{"date", "targets": {...}, "consumed": {...}}` keeping today's key names; `consumed` also gets `fiber_g`. Sums are rounded to one decimal (calories stay whole). A user with no targets gets `null` targets. A user whose profile row does not exist yet also gets `null` targets with their real totals, not a 404 (the profile is created on first load of `/api/profiles/me`, which may not have happened).
12. `MealResponse` must still read old rows where macros or `meal_type` are null.

## Cardio and steps

13. `CardioSessionCreate`: `id` (UUID, optional, idempotent exactly like meals), `activity_type` (required, closed list), `intensity` (required, closed list), `duration_minutes`, `calories_burned` (optional), `distance_km` (optional), `date`. The old column `type` is NOT NULL in the database, so write `type` = the activity type on insert. Do not accept or return `type`. `CardioSessionResponse` must read old rows where `activity_type` or `intensity` is null.
14. `POST /api/cardio/sessions` 201, idempotent on `id` as in item 6. `DELETE /api/cardio/sessions/{id}`: 404 when nothing matched.
15. `POST /api/cardio/steps`: upsert per user and day (exists), 0 to 100000.
16. `GET /api/cardio/sessions?days=7` and `GET /api/cardio/steps?days=7` (`days` 1 to 90): "last N days" means the user's local today and the N-1 days before it, from the profile timezone. Today's code uses UTC and returns N+1 days. Sessions: newest day first, then newest created first.

## Tests to include (new files `backend/tests/test_meals.py`, `backend/tests/test_cardio.py`)

- Every bound at its edge: lowest and highest accepted, one step outside refused with 422 (parametrised); every closed list value accepted, an unknown one refused.
- Idempotent create (same id twice gives one row, 201 then 200, second body ignored), the 23505 race, someone else's id 409.
- Partial update leaves other fields alone; explicit null rules; empty body; another user's meal 404 and unchanged; delete of nothing 404.
- The windows at a fixed moment for `Asia/Kolkata`, `America/Los_Angeles` and UTC where the local date differs from the UTC date, including the first day in the window being kept and the day before it left out. Patch the clock in one place, not with real time.
- Summary with targets, with null targets, with no profile row, with null macros on an old row, and with no meals (zeros).
- Recent: order, one per name, limit, another user's meals never shown.
- 401 for every endpoint here.

## Out of scope

The estimate endpoint (batch 3), weight endpoints (they also use UTC windows: list it under "Noticed"), Dart.
