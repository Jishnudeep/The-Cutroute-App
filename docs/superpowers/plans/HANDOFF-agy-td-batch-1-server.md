# Batch 1: server and migration

Commit message: `feat: cardio budget setting on the server, with migration 007`. No app code in this batch.

## 1. Migration file

`backend/migrations/007_cardio_adds_to_budget.sql`, exactly:

```sql
-- 007: a profile setting that lets cardio calories count toward the daily
-- calorie budget. Off by default. Adds one column and changes no existing row
-- values. Safe to run more than once.
BEGIN;

ALTER TABLE profiles
  ADD COLUMN IF NOT EXISTS cardio_adds_to_budget boolean NOT NULL DEFAULT false;

COMMIT;

NOTIFY pgrst, 'reload schema';
```

Do not apply it.

## 2. The server must work before the migration is applied

The server can be deployed while the column does not exist yet. Nothing that works today may break.

- **Reading:** a missing column means `false`. `GET /api/profiles/me` and `GET /api/meals/summary` keep returning 200. Never name `cardio_adds_to_budget` in a `select(...)` column list: PostgREST rejects the whole query. Read the profile with `select("*")` and `.get("cardio_adds_to_budget")`.
- **Writing:** `PUT /api/profiles/me` with `cardio_adds_to_budget` returns **503** with the detail `Counting cardio calories isn't available yet. The database needs an update.` when PostgREST reports the column as missing (error code `PGRST204` or `42703`, with the column name in the message). Every other database error behaves as before. Updates that do not send the field keep working.

## 3. Profile

- `ProfileResponse` has `cardio_adds_to_budget: bool = False`. A stored `null` or a missing key both give `false`.
- `ProfileUpdate` accepts `cardio_adds_to_budget` as `true` or `false`. An explicit `null` is a 422, not a database error.

## 4. Meal summary

`GET /api/meals/summary` returns two more fields beside the existing ones, for the requested date:

- `cardio_adds_to_budget: bool` - the user's setting.
- `cardio_kcal: int` - the sum of `calories_burned` over that user's cardio sessions on that date. Sessions with no calories add nothing. Nothing is estimated. It is returned whether the setting is on or off.

`targets` and `consumed` do not change. The app works out the budget.

## 5. Fake database

In `backend/tests/fakes.py`, add the column to `CUTROUTE_TABLE_COLUMNS["profiles"]`, and give `FakeSupabase` a way to behave like a database without it: writing the column raises `PGRST204` as `_validate_columns` already does, naming it in a `select` column list raises `APIError` with code `42703`, and `select("*")` rows lack it.

## Tests (through the HTTP client fixture, written first)

- Summary with no cardio: `false`, `0`.
- Cardio kcal: only the requested date, only this user, sessions without calories ignored, more than one session added up.
- Setting saved with `PUT`, then returned by the profile and the summary.
- `null` is a 422.
- Without the column: profile GET 200 with `false`; a new user's first profile GET still works; summary 200 with `false` and the right `cardio_kcal`; `PUT` of the setting is 503 with the exact detail; `PUT` of `step_goal` still works.
- Another database error on a profile update is not turned into that 503.

## Final message

The test counts you actually got, the commit hash, and anything you noticed and did not fix.
