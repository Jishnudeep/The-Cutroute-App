# Handoff to Antigravity: build CutRoute Plan 1

You are taking over from a Claude Code session that did the product review, the design and the plan. You do the building. The owner (Jishnudeep) supervises. Read this whole file before touching anything.

## 1. Read in this order

1. `docs/superpowers/specs/2026-10-22-cutroute-product-review-design.md`: the approved design. It is the source of truth. Do not change a decision in sections 4, 5 or 11 on your own.
2. `docs/superpowers/plans/2026-10-22-foundation-and-workout-logging.md`: Plan 1, 17 tasks with checkbox steps. Do these in order.
3. `CLAUDE.md` and `.claude/CLAUDE.md` at the repo root: coding standards for Flutter, FastAPI and Supabase. Follow them. (Ignore the Repowise tool instructions in them; those tools are not available to you.)
4. The repo rule `.agents/rules/code-languages.md` lives in the main checkout (`D:\Gen AI Projects\CutRoute`), not this worktree. Its content: this is Dart/Flutter for the mobile UI and Python FastAPI for the backend, follow best practice for both, and review generated code to make sure it has the intended effect. Treat that as binding.

## 2. Where you work

- Work in this worktree only: `D:\Gen AI Projects\CutRoute\.claude\worktrees\relaxed-banach-8ec393`, on branch `claude/relaxed-banach-8ec393`. Do not work in `D:\Gen AI Projects\CutRoute` itself and do not switch branches.
- The plan and this file are uncommitted. Your first commit is `docs: add Plan 1 and Antigravity handoff` containing only `docs/superpowers/plans/` (and the design doc is already committed).
- Commit after every task with the message given in the plan. Never push, never force anything, never amend published history. Stage specific files (no `git add -A`). If git asks for an identity, use `git -c user.name="Jishnudeep" -c user.email="bjishnudeep@gmail.com" commit ...` for that command; do not edit git config.
- Tick the checkbox of each finished step in the plan file as you go (that is your progress record), and keep a short running log in `docs/superpowers/notes/progress.md`: task, what changed, test result, anything surprising.

## 3. Stop-and-ask gates (non-negotiable)

You must stop and wait for the owner's explicit yes in chat before each of these:

1. **Any change to the live Supabase project `ryycjqqfralolbshuaru`** (Plan Task 5 steps 4 and 5). It is shared with the owner's other apps. Only CutRoute's 12 tables are in scope. Never touch `journl_*`, `workout_exercises`, `claims`, `results`, `bias_ratings`, `eval_runs`. Do not re-run migrations 001 to 005.
2. **Creating a hosting account, deploying, or setting secrets on a host** (Task 10 step 5).
3. **Anything involving keys:** never paste, print, commit or log a key. The anon key, JWT secret and Gemini key go in a git-ignored `backend/.env` that the owner creates, and in the host's settings. If a key is missing, ask the owner to create the file; do not look for keys elsewhere on the machine.
4. **Adding dependencies beyond those named in the plan**, changing the closed lists or limits in the plan's Global Constraints, or deviating from a design decision.
5. **Destructive actions:** deleting files you did not create, `git reset --hard`, `git clean`, dropping tables, `rm -rf`.

Do not start the app with `--dangerously-skip-permissions`. Do not use the owner's real account for tests; the end-to-end script creates a throwaway account.

You have no Supabase connector in Antigravity (`agy mcp list` is empty). For Task 5 steps 1, 4 and 5 (read the live schema, apply the migration, verify), write the exact SQL or queries to a file, tell the owner, and the owner either runs them in the Supabase dashboard SQL editor or asks the Claude Code session in this app, which has the connector, to run them. Paste results back into `docs/superpowers/notes/live-schema-2026-10-22.md`. Continue with other tasks in the meantime where they do not depend on the live schema: Tasks 1 to 4 and 6 to 10 can be built and tested against the fake client without it.

## 4. Environment facts

- Windows 11, PowerShell. Repo root for Python commands is the worktree root, because the backend imports as `backend.*`.
- Python 3.12 via `uv` (`C:\Users\MSI\.local\bin\uv.exe`). Run backend tests with `uv run pytest backend/tests -q` from the worktree root. The backend dev dependencies (pytest, pytest-asyncio) are added by Task 1.
- Flutter 3.47.x at `C:\src\flutter` (on PATH), JDK 17, Android SDK 36 at `C:\Android\Sdk`. Run Flutter commands from `cutroute-ui/`: `flutter pub get`, `flutter analyze`, `flutter test`, `dart format .`. No phone is connected yet, so device runs wait for the owner.
- No `backend/.env` exists. Tests must not need one (the harness in Task 1 overrides settings).
- `supabase==2.16.0` was bumped because 2.4.5 failed to import, and the code has never run against it. Probe it first (see skill list below) before relying on its behaviour.
- Flutter packages `dio`, `flutter_secure_storage`, `flutter_riverpod`, `mocktail` are new. `pubspec.lock` is git-ignored.

## 5. Working method (replaces the superpowers skills, which you do not have)

The plan header names Claude Code skills. Ignore that line and use this method for every task:

1. **Read the task and its Interfaces block.** Names and signatures there are fixed; later tasks depend on them. If you must change one, update the plan file in the same commit and fix every later task that uses it.
2. **Red:** write the failing tests exactly as the plan says. Run them. Confirm they fail for the stated reason, not because of a typo.
3. **Green:** write the smallest code that passes. No extra features, no speculative options.
4. **Run the whole relevant suite** (`uv run pytest backend/tests -q`, or `flutter analyze` plus `flutter test`). Paste the real pass/fail counts into the progress log. Do not claim a result you did not see.
5. **Review your own diff before committing:** `git diff --stat`, then read it. Check it against the task, the Global Constraints, `CLAUDE.md`, and the Review Focus list in the plan. Look for: swallowed exceptions, naive datetimes, secrets, UTC where local date is needed, unbounded inputs, a closed list that does not match, a test that cannot fail.
6. **Commit** with the plan's message. One task, one commit (plus fix-up commits if needed).
7. **If something breaks and the cause is not obvious,** reproduce it with the smallest test, form a hypothesis, check it with a probe, then fix the cause. No guess-and-retry loops, no disabling tests, no weakening an assertion to get green.
8. **At the end of each Part (A, B, C)** do a fresh review pass over the whole part: read the diff as a stranger, run everything again, and write what you checked into the progress log.

## 6. Skills to use (installed in `~/.agents/skills`)

Load each when its task comes up. If a skill conflicts with the plan or the design doc, the design doc wins.

| When | Skill | Why here |
|---|---|---|
| Before Task 1, and before Task 6 | `verifying-external-behavior` | Probe `supabase==2.16.0`, `python-jose` with HS256 and RS256/ES256 tokens, and the real JWKS URL for the project, with throwaway scripts, before writing code that depends on them. |
| Tasks 1, 2, 3, 4, 7, 8, 9 | `testing-python-libraries` | pytest fixtures, parametrisation (the limits and bounds tables), and mocking style. |
| Tasks 1 to 10 | `improving-python-code-quality` | Ruff and mypy settings; keep type hints native (`str | None`). |
| Tasks 6, 10 | `building-python-web-apps` | FastAPI structure, pydantic-settings config, container and health-check conventions. Use its ideas only; CutRoute uses Supabase, not SQLAlchemy or Stripe. |
| Tasks 2, 7, 8, 9 | `designing-python-apis` | Consistent names, error contracts and closed lists across endpoints. |
| Tasks 6, 10, 17 | `auditing-python-security` | Run Bandit and detect-secrets over `backend/`; check tracebacks and logs never expose tokens or keys. |
| Task 6, 10 | `wiring-application-config` | Settings must fail loudly on a missing or misspelled key, not silently default. |
| Task 5 | `guarding-destructive-operations` | The migration drops and recreates `exercises`; put the row-count guard before the first mutation and keep the transaction. |
| Every task | `keeping-git-repos-clean` | No `.env`, build output or scratch files committed; check `git status` before each commit. |
| Tasks 8, 9 | `reporting-derived-metrics` | One-rep-max and personal-record maths on tiny samples: first workout, one set, zero reps. Return `None`, not 0. |
| Tasks 14, 15, 16 | `designing-interaction-states` | Loading, empty, error and confirmation states and their copy on every screen you touch. |
| Tasks 12, 14, 15, 16 | `building-accessible-interfaces` | 48 dp and 56 dp targets, labels on every control, contrast measured (hint at least 4.5:1), large text scale. Apply the principles to Flutter `Semantics`; its web examples do not apply literally. |
| Tasks 15, 16 | `designing-interfaces` | Introduce the type scale and colour tokens before restyling; keep the existing blue/sage/coral identity; no gradient headline text, glow shadows or side stripes. |
| Task 10, 17 | `reproducing-ci-locally` | If a CI workflow is added later, derive the commands from it. For now, use it to write one script or doc that runs backend tests, `flutter analyze` and `flutter test` the same way every time. |
| Whenever something fails | `writing-defect-reports` | Establish the real cause and what a user would see before you write a finding in the progress log. |
| Plan 2 onward (not Plan 1) | `building-llm-backed-features` | Gemini photo and text estimates: structured output, bounds validation, keeping live-model calls out of default tests. |
| Plan 2 onward | `shipping-build-artifacts` | Android and iOS release builds as a real gate. |

Skills deliberately not needed for this plan: `building-browser-extensions`, `building-go-projects`, `building-rust-crates`, `building-scala-projects`, `building-swift-apps`, `shipping-swift-apps`, `building-python-clis`, `building-python-mcp-servers`, `building-python-communities`, `documenting-python-libraries`, `packaging-python-libraries`, `managing-python-releases`, `designing-marketing-pages`, `rendering-untrusted-content`, `normalizing-text-for-measurement`.

## 7. Traps already found (so you do not repeat them)

- The old `exercises` table is per-routine. The new catalog replaces it (Task 5). The Dart `Exercise` model and `MockData.routines` go away in Task 13; do not keep both.
- Recovery rules exist twice today (Python `recovery_service.py` and a copy in `workout_feedback_screen.dart`). Keep only the backend one (Tasks 9, 16).
- The calendar and every "last N days" window used UTC. Use `local_date` and the user's timezone (Tasks 4, 8).
- `if not profile.get(field)` treats a legitimate zero as missing. Compare against `None` (Task 3).
- `TextEditingController` created inside `build` loses typed text. Keep controllers in `State` or a notifier.
- Some Dart screens still use `MockData` for features that Plan 1 does not cover (dashboard, nutrition, cardio, AI reviews). Leave them on mock data. Do not delete `MockData` itself; remove only the pieces named in Tasks 13 and 16.
- Muscle keys are `rear_delts`, `lower_back` on the wire; the UI label is "Rear delts", "Lower back".
- The end-of-workout feedback screen must be skippable, and skipping must still leave the session completed (Tasks 9, 16).

## 8. Done means

All 17 tasks ticked, `uv run pytest backend/tests -q` and `flutter analyze` plus `flutter test` green with the counts recorded, the end-to-end script exit 0 against the hosted URL, the manual phone checklist filled in with real pass or fail, and the progress log up to date. Then stop, summarise for the owner, and do not start Plan 2.
