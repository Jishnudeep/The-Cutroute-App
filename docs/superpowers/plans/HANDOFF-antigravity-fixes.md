# Handoff to Antigravity: four CutRoute fixes

Read `HANDOFF-antigravity.md` first (working method, stop-and-ask gates, environment) and `docs/superpowers/notes/progress.md`. Everything there still applies. You work in THIS worktree (`...\.claude\worktrees\stoic-vaughan-1a520c`, branch `claude/stoic-vaughan-1a520c`). One commit per task, staged by file name, no push. Add a row per task to `progress.md`.

Method for every task: write the failing test, run it and confirm it fails for the stated reason, make the smallest fix, run the full suite (`uv run pytest backend/tests -q` from the worktree root; `flutter analyze` and `flutter test` in `cutroute-ui`), read your own diff, commit. A reviewer will revert each fix and check the new test goes red, so the test must truly depend on the fix.

`backend/.env` is git-ignored and absent here. Tests must not need it. Never print, log or commit any key value.

Out of scope, do not touch: hosted deployment, the Android phone checklist, removing sample-data buttons, any change to the live Supabase schema or project.

## Task 1: Real IANA timezone

Problem: `cutroute-ui/lib/core/api/api_client.dart` defaults `timezone` to `DateTime.now().timeZoneName` (e.g. "India Standard Time"). The backend accepts only IANA names (`Asia/Kolkata`), so it silently falls back to UTC.

Approved: add the `flutter_timezone` package, for this purpose only. Before using it, check its current name, version and API on pub.dev (the API changed across major versions, e.g. `getLocalTimezone()` may return a string or an object). Do not add any other dependency.

Acceptance:
- A test (written first) shows the app sends the IANA name from a timezone provider as the `X-Timezone` header, and that the old behaviour (a non-IANA label) is not sent. Inject the provider so tests do not need a platform channel.
- Production wiring uses `flutter_timezone`; if the lookup fails, fall back to `UTC` and log it (not silent).
- Backend `validate_timezone` and its UTC fallback are unchanged; backend tests still pass.
- Commit: `fix: send the real IANA timezone from the app`

## Task 2: Config fails loudly

Problem: `backend/config.py` ends with `try: settings = Settings() except Exception: settings = None`. A missing key then fails later with a confusing error.

Acceptance:
- A missing or invalid required setting (`SUPABASE_URL`, `SUPABASE_KEY`) makes loading settings raise at startup with a clear message that names each offending setting (e.g. "Missing or invalid required setting(s): SUPABASE_URL, SUPABASE_KEY. Set them in backend/.env or the environment.").
- The message must never contain any setting value. Pydantic validation errors can echo `input_value`; do not forward them.
- Tests first: (a) one that pins the exact message format with the settings missing, (b) one that sets a recognisable fake secret value for an invalid setting and proves the message and the logs contain neither it nor any fragment of it.
- `settings` must no longer be `None` anywhere; fix any code that checked for `None`. The test harness in `conftest.py` must still let the suite run with no `.env`.
- No bare `except: pass`, no swallowed exceptions.
- Commit: `fix: fail at startup with a clear message when required settings are missing`

## Task 3: Exercise picker shows errors

Problem: `cutroute-ui/lib/screens/routine_editor_screen.dart` (the exercise picker bottom sheet) swallows a failed catalog search and shows an empty list with no message.

Acceptance:
- Widget test first, in `cutroute-ui/test/screens/routine_editor_screen_test.dart`: a failing search shows an error message and a Retry button; tapping Retry runs the search again and shows results; a successful search with zero matches still shows the normal empty state, distinct from the error state.
- Follow the project's existing error-state pattern (see the error state with retry in `workouts_routines_screen.dart`), same wording style, 48 dp retry target, readable by screen readers.
- Commit: `fix: show an error and retry when the exercise search fails`

## Task 4: Two-user security check script

Create `backend/scripts/two_user_rls_check.py` and a fake-backed pytest `backend/tests/test_two_user_rls_check.py`. Model the script on `backend/scripts/e2e_slice.py` (same CLI style, base URL argument, throwaway users).

The script: signs up two throwaway users (A and B) through the backend HTTP API; as A creates a routine, starts a workout session, logs sets, finishes it and submits feedback; then using only B's token tries to read, update and delete A's routine, A's workout session, A's sets and A's feedback. Every attempt must return not-found (404) or an empty result and must never include A's data; anything else is a failure with a clear message naming the attempt (never printing tokens, passwords or response bodies containing A's data). It deletes both users at the end, also when a check fails (try/finally). Exit code 0 only if all attempts were blocked and cleanup succeeded.

Check what endpoints actually exist (routers) and cover every one that touches those four resource types; if an endpoint for an action does not exist, say so in the script output and progress log instead of inventing it. User deletion: find how e2e_slice.py cleans up and reuse the same approach; if that needs a service-role key, stop and ask rather than adding one.

**Owner decision (2026-12-12) on user cleanup:** no service-role key. The script cleans up only what it created (routines, exercises, sessions/sets/feedback where an endpoint allows, cancel any open session) and signs both users out, in try/finally. At the end, whether it passed or failed, it prints the two throwaway account emails (never passwords or tokens) under a clear heading such as "Delete these throwaway auth users:". The director deletes those auth users afterwards with the Supabase connector. Use a recognisable email prefix like `rls-check-<random>@example.com` (match whatever e2e_slice.py uses for its throwaway domain) so they are easy to find.

Pytest: test the script's logic against fakes or a stub HTTP layer: (a) all-blocked passes, (b) a leak (B receives A's data) fails and is reported, (c) cleanup still runs when a check raises. The leak test must fail if the assertion logic were removed.

HARD RULE: do NOT run `two_user_rls_check.py` against the live Supabase project or any real backend URL. Running it creates and deletes real users; only the director runs it, after the owner says yes. Tests only.

Commit: `test: add a two-user row-level-security check script`

## Stop and report

When all four are committed, write the full-suite counts in `progress.md`, then stop and say you are done. Do not start anything else.
