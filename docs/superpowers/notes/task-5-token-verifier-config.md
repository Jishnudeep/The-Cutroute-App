# Task 5 (owner-approved follow-up): fail at startup when no token verifier is configured

Same method and gates as `HANDOFF-antigravity.md` and `HANDOFF-antigravity-fixes.md`: test first, confirm it fails for the stated reason, smallest fix, full suites, read your diff, one commit. No new dependencies, no live Supabase changes, never print or log a setting value. Do not touch anything outside this task.

## Problem

`backend/config.py` lets the backend start with neither `SUPABASE_JWT_SECRET` nor `SUPABASE_JWKS_URL` set (or both blank). `backend/dependencies.py` `verify_token` then answers every authenticated request with a bare 401 "Could not validate credentials", so the app looks broken with no hint why. Task 2 made required settings fail loudly; this closes the same gap for the token verifier.

## Acceptance

- Loading settings with neither verifier set, or with both blank/whitespace, raises `ConfigurationError` at startup with this exact message (no values):
  `Missing token verifier setting: set SUPABASE_JWT_SECRET or SUPABASE_JWKS_URL in backend/.env or the environment.`
- If `SUPABASE_URL`/`SUPABASE_KEY` are also missing, the existing Task 2 message must still name them; report both problems in one error rather than hiding one (decide a clear combined format and pin it in a test).
- `SUPABASE_JWKS_URL`, when set, must be an `https` URL with a host; otherwise it is reported as invalid by name, value never shown. (`http` is not acceptable for key material.)
- Setting only the secret, or only the JWKS URL, starts fine. Blank values are normalised to `None` so `verify_token`'s existing checks stay correct.
- Tests first in `backend/tests/test_config.py`: (a) neither set → exact message; (b) both blank → same; (c) only secret → loads; (d) only JWKS URL → loads; (e) invalid JWKS URL → named, and a recognisable fake value appears in neither the message, the formatted traceback nor the logs; (f) missing URL/KEY plus missing verifier → combined message pinned.
- The test harness (`conftest.py`) still runs the whole suite without a `.env`.
- Update `backend/.env.example` comments and `docs/deploy.md` (if it lists settings) to say at least one of the two is required.
- Commit: `fix: fail at startup when no token verifier is configured`

Record the suite counts in `progress.md`, then stop and report. Do not start anything else.
