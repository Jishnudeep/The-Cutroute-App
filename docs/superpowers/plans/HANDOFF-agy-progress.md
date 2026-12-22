# Handoff to agy: weight logging and the Progress tab (master brief, step 2)

Read this first, then the batch brief you are given (`HANDOFF-agy-pg-batch-N-*.md` in this folder). These rules apply to every batch. You write all the code; a director session reviews every diff and sends you back with fixes.

## What we are building

Step 2 of an accepted redesign: the server pieces (batch 1), the log-weight sheet and the Progress screen with its Weight view (batch 2), the Food view (batch 3), the Workouts and Lifts views (batch 4), the tab bar swap with AI Reviews, the fiber line and the step goal (batch 5), and a last pass (batch 6).

Step 1 (workout logging, lift graphs, past workouts, Recovery) is already on this branch. Reuse it: `core/theme/orange_theme.dart`, `core/widgets/metric_charts.dart`, `core/widgets/number_stepper.dart`, `features/lifts/`, `screens/lift_detail_screen.dart`, `screens/past_workout_screen.dart`, `features/workouts/workout_orange_widgets.dart`.

**Not in this step, do not build any of it:** the Today screen, opening the app on Today, the + button, the `cardio_adds_to_budget` setting (it needs a migration), and the orange look on the Workouts, Nutrition and Cardio tabs. The sketches show a future "Today" tab: ignore it.

## Source of truth

- `docs/superpowers/specs/2026-12-21-today-and-progress-brief.md`: section 5 (the four Progress views, Smaller additions, Log-weight sheet), section 6 and section 8.
- Sketches in `.impeccable/mocks/progress/`: `progress-weight`, `progress-food`, `progress-workouts`, `progress-lifts`. Each has a `.png` (look at it) and an `.html` with the exact sizes, spacing and colours (read it). The screens must match them at 390 wide. Where the batch brief and a sketch differ, the batch brief wins.
- `backend/migrations/`: the live columns. **No new migration may be written.** If you need a column or a key that does not exist, STOP and say so.
- `CLAUDE.md` and `.claude/CLAUDE.md`: coding standards (ignore the Repowise tool instructions; those tools do not exist here).

## Where you work

- Only `D:\Gen AI Projects\CutRoute\.claude\worktrees\workouts-lifts-recovery-360773`, branch `claude/workouts-lifts-recovery-360773`. Do not switch branches, do not touch any other checkout.
- Flutter commands run from `cutroute-ui/`. Flutter is at `C:\src\flutter\bin`.
- Backend tests run from the repo root of this worktree: `uv run --project backend pytest backend/tests -q`.
- Baseline before batch 1: backend 511 passed; `flutter analyze` 0 issues; `flutter test` 950 passed, 0 failed.
- `flutter pub get` rewrites line endings in `cutroute-ui/{linux,macos,windows}/flutter/generated_*` files. Never stage those.

## The orange look

Same tokens and fonts as step 1 (`orange_theme.dart`). Used by the Progress screen and the sheets opened from it. AI Reviews, Nutrition and Profile keep their current look. One solid orange block per screen holds the most important number. Selected chips are cream, not orange. Straight bars, never rings. Plain words. No scores, no streaks, no invented numbers. **No red for over target.**

## Rules (every batch)

1. **Tests first.** Write the failing test, run it, see it fail for the stated reason, then write the code. The director breaks rules by hand to check tests go red, so a test that cannot fail is rejected. Flutter tests go through the real user path (build the real screen, tap the real button). Backend tests go through the HTTP client fixture (pure functions may also be tested directly).
2. `flutter analyze` 0 issues, `flutter test` all green, backend pytest all green. Run `dart format` on the files you touched, and only those.
3. **No new dependencies**, in Dart or Python. `fl_chart` and `google_fonts` are already there. If you think you need another, STOP and say so.
4. Never open, read, write or print `backend/.env`. Never run anything in `backend/scripts/`. No live Supabase, Gemini or other network calls: tests use fakes. Never print or log keys, tokens, or what the user typed or logged.
5. Do not push. Do not switch branches. Do not use `git add -A` or `git add .`; stage files by name. Never amend or rebase existing commits. No `git stash`, `git reset`, `git clean`, `git checkout -- .`.
6. Stay inside the batch. List other problems under "Noticed, not fixed" in your final message.
7. Plain-language copy for people who are not technical. No raw exception text, no marketing words, correct singular and plural (`pluralize`). No em dashes in copy. Sentence case, no all-caps labels.
8. **No invented numbers.** Every number on screen comes from the user, the server or a labelled estimate. If something is missing, leave it out or say so; never show a zero or a default as if it were real. A day with nothing logged is a gap, never a zero, and is left out of averages. Every empty state says what to do next. Every load has a loading state and an error state with a way to retry, and each Progress view fails on its own.
9. Accessibility: touch targets at least 48 dp; text follows the system size (`Text`/`Text.rich`, no `RichText`, no `FittedBox` on text); minimum text size 12 sp; `tooltip` on every `IconButton`; text contrast at least 4.5:1; colour is never the only signal; **every chart has a text equivalent for screen readers**; errors are live regions; section titles are headings. Layouts hold at 390 wide and at 360x640, at text scale 1.0, 1.3 and 2.0 (use `test/test_utils/layout_harness.dart`).
10. Reuse, do not duplicate: `ErrorBanner`, `userMessageFor`, `confirmDestructive`, `pluralize`, `NumberStepper`, `formatCommaInt` and the other helpers in `lib/core/utils/date_formatting.dart`, `FakeBackend`, `session_volume`, `fetch_all_rows`.
11. State: Riverpod and the repository pattern like `lib/features/cardio/`. Business logic lives in `lib/features/...`, not in widgets. Add every new provider that holds user data to `lib/features/auth/user_state_reset.dart`, with a two-user test.
12. Nothing uses `ref` or `context` after dispose. A double tap never sends two requests or pushes two screens.
13. **Days are calendar days on the user's clock.** In Dart use `parseWireDate`, `stripTime`, `stepCalendarDay` (never `subtract(Duration(days: 1))`) and an injectable clock. In Python use `backend/services/dates.py`; the user's today is `today_in(profile timezone)`. Test just before and just after midnight with a fixed clock. Weeks run Monday to Sunday.
14. **Row limits:** the database returns at most 1,000 rows per request, silently. Any query that can return more must page through (`fetch_all_rows`) with a stable order, and must be tested with more than 1,000 rows. `FakeSupabase` enforces the same cap.
15. Every database query uses the per-request client of the signed-in user (`Depends(get_supabase_client)`), filtered by `user_id`.
16. Python: native type hints, Pydantic v2, thin endpoints that hand work to a service, `logging` not `print`, no swallowed exceptions.
17. **Never two scales on one chart.**

## Process per batch

1. Read the batch brief and the code it names. Write the failing tests. Run them and keep the output.
2. Build it. Run everything in rule 2. Read your own diff against the brief and these rules.
3. Add one row to `docs/superpowers/notes/progress.md` under the heading "Progress tab, step 2 (2026-12)" (create it at the end of the file the first time, with the same four columns as the tables above it): batch, what changed, counts as you saw them, surprises. Keep the row short.
4. Commit with the message the batch brief gives. Small commits are welcome inside a batch; review fix-ups are separate commits.
5. Final message: files changed (one line each), tests that failed first and now pass, counts as actually run, "Noticed, not fixed", and anything you could not do. Never claim something you did not run.

## Stop and ask (end your turn with the question, do not guess)

- A new migration, a missing column or unique key, anything live.
- A new dependency.
- A product decision the brief does not answer.
