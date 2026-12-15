# Director review, round 1 (fixes branch)

Verified by the director: backend 119 passed, `flutter analyze` 0 issues, `flutter test` 101 passed. Reverting each fix turns its tests red (config 4/5, picker 2/2, timezone mutant caught, RLS leak tests caught). No secrets committed. Tasks 1-3 are accepted apart from the small items below. Task 4 needs rework.

Same method as before: test first, run everything, read your diff, one fix-up commit per task (`fix: ...` / `test: ...`). Do NOT run the script against any live backend.

## Must fix (task 4: `backend/scripts/two_user_rls_check.py`)

1. **The checks cannot detect missing RLS.** Every check goes through backend routers that already filter with `.eq("user_id", user_id)` in Python (e.g. routines.py:124, workouts.py:155). If RLS were switched off, B would still be blocked and the script would pass. Keep the API checks, and add a second section that talks to Supabase PostgREST directly with B's access token: `GET/PATCH/DELETE {SUPABASE_URL}/rest/v1/<table>?id=eq.<A's row id>` with headers `apikey: <SUPABASE_KEY>` (anon key), `Authorization: Bearer <B token>`, `Prefer: return=representation`. Cover A's routine, routine_exercises, workout session, logged sets and feedback rows (take exact table and column names from `backend/migrations/006_cutroute_data_model.sql`; to get A's set and feedback row ids, read them with A's token the same way). Every read and every PATCH/DELETE must return `[]` (or 404/401/403); never A's row. Then read the same rows with A's token and confirm they are unchanged. Read SUPABASE_URL/SUPABASE_KEY via `backend.config.settings`; never print them. Extend the fake-backed tests: a leak through the direct-PostgREST path must fail the run.
2. **Remove forged tokens.** Delete `generate_test_jwt`, the `--jwt-secret` / `SUPABASE_JWT_SECRET` fallback and the `--token-a` / `--token-b` arguments. If sign-up does not give a real token (sign-up 202 then sign-in fails), fail with a clear message. The check must only run as real Supabase users.
3. **Owner decision not followed: print the emails.** Record each throwaway email as soon as its sign-up request is sent (the account may exist even if a later step fails), and in `finally` always print them under the heading `Delete these throwaway auth users:` (emails only, never passwords or tokens). Test it, including the 202-then-sign-in-fails case.

## Should fix (small)

4. Task 4: also check that B's `GET /api/exercises` does not include A's custom exercise, and that B's `DELETE /api/exercises/{id}` on it is blocked (A can still see it afterwards).
5. Task 2 (`backend/tests/test_config.py`): in `test_startup_import_fails_loudly_without_leaking_values` add `assert fake_secret not in combined_output`. Remove `test_settings_is_never_none` (it passes without the fix).
6. Task 1 (`api_client.dart`): resolve the timezone once per ApiClient and cache the Future instead of a platform-channel call on every request. Keep the tests green and add one that the provider is called once across two requests.
7. Task 3: clear `_createError` when the user leaves create mode, so a stale error is not shown.

Not required: startup check that at least one of SUPABASE_JWT_SECRET / SUPABASE_JWKS_URL is set (logged as a follow-up for the owner).

When done: full suites, counts in progress.md, then stop and report.
