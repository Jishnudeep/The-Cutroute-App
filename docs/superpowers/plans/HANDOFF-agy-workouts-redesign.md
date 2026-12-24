# Handoff to agy: workout logging, lift graphs, past workouts and recovery (master brief)

Read this first, then the batch brief you are given (`HANDOFF-agy-wr-batch-N-*.md` in this folder). These rules apply to every batch. You write all the code; a director session reviews every diff and sends you back with fixes.

## What we are building

Step 1 of an accepted redesign: the server pieces (batch 1), the orange look plus the lift detail and past workout screens (batch 2), the workout logging screen (batch 3), the Recovery screen (batch 4) and a last pass (batch 5).

**Not in this step, do not build any of it:** the Progress tab, the Food and Weight views, Today, any change to the tab bar, the cardio budget setting, `/api/workouts/stats`, `/api/meals/daily`, and recolouring screens other than the four named above. The sketches show a future tab bar: ignore it.

## Source of truth

- `docs/superpowers/specs/2026-12-21-today-and-progress-brief.md` (sections "Past workout", "Progress: Lifts view" for the lift detail, "Workout logging", "Recovery", and section 8).
- Sketches in `.impeccable/mocks/progress/`: `workout-logging`, `progress-lift-detail`, `past-workout`, `recovery`. Each has a `.png` (look at it) and an `.html` with the exact sizes, spacing and colours (read it). The screens must match them at 390 wide. Where the batch brief and a sketch differ, the batch brief wins.
- `.impeccable/mocks/current/`: how Recovery looks today.
- `PRODUCT.md`.
- `backend/migrations/`: the live columns. **No new migration may be written.** If you need a column or a key that does not exist, STOP and say so.
- `CLAUDE.md` and `.claude/CLAUDE.md`: coding standards (ignore the Repowise tool instructions; those tools do not exist here).

## Where you work

- Only `D:\Gen AI Projects\CutRoute\.claude\worktrees\workouts-lifts-recovery-360773`, branch `claude/workouts-lifts-recovery-360773`. Do not switch branches, do not touch any other checkout.
- Flutter commands run from `cutroute-ui/`. Flutter is at `C:\src\flutter\bin`.
- Backend tests run from the repo root of this worktree: `uv run --project backend pytest backend/tests -q`.
- Baseline before batch 1: backend 497 passed; `flutter analyze` 0 issues; `flutter test` 748 passed and 8 failed (all 8 in `test/flows/cardio_flow_test.dart`; batch 1 fixes them first).
- `flutter pub get` rewrites line endings in `cutroute-ui/{linux,macos,windows}/flutter/generated_*` files. Never stage those.

## The orange look

Already decided, do not reopen. Dark only, kg only.

| Token | Value |
|---|---|
| background | `#15130f` |
| card | `#2c2821` (the sketches' `#26221c`, lightened a little on purpose) |
| raised/quiet fill (done chip, track) | `#3a342b` |
| text | `#f4efe6` |
| secondary text | `#c9c0b2` |
| accent | `#ff9240` |
| on accent | `#1f1003` |
| outline (buttons, chips) | `#8f8575` (also the grey of past bars) |
| divider | `#4a4238` |
| divider on the orange block | `#b5601f` |
| recovery: ready / almost / resting / no estimate | `#ff9240` / `#c26e30` / `#8a5229` / `#3d372e` |

- Fonts: Bricolage Grotesque for titles and big numbers, Inter for everything else, both through `google_fonts` (already a dependency).
- **One solid orange block per screen** holds the most important number or control. Selected chips are cream (`#f4efe6`) with `#1f1003` text, not orange.
- Straight bars, never rings. Plain words ("effort 8 of 10", never "RPE"). No scores, no streaks, no invented numbers.
- The tokens are new and used **only** by the four screens and the dialogs and sheets opened from them. Every other screen must look exactly as before.

## Rules (every batch)

1. **Tests first.** Write the failing test, run it, see it fail for the stated reason, then write the code. The director breaks rules by hand to check tests go red, so a test that cannot fail is rejected. Flutter tests go through the real user path (build the real screen, tap the real button). Backend tests go through the HTTP client fixture.
2. `flutter analyze` 0 issues, `flutter test` all green, backend pytest all green. Run `dart format` on the files you touched, and only those.
3. **No new dependencies**, in Dart or Python. `fl_chart` and `google_fonts` are already there. If you think you need another, STOP and say so.
4. Never open, read, write or print `backend/.env`. Never run anything in `backend/scripts/`. No live Supabase, Gemini or other network calls: tests use fakes. Never print or log keys, tokens, or what the user typed or logged (the private note above all).
5. Do not push. Do not switch branches. Do not use `git add -A` or `git add .`; stage files by name. Never amend or rebase existing commits. No `git stash`, `git reset`, `git clean`, `git checkout -- .`.
6. Stay inside the batch. List other problems under "Noticed, not fixed" in your final message.
7. Plain-language copy for people who are not technical. No raw exception text, no marketing words, correct singular and plural (`pluralize`). No em dashes in copy. Sentence case, no all-caps labels.
8. **No invented numbers.** Every number on screen comes from the user, the server or a labelled estimate. If something is missing, leave it out or say so; never show a zero or a default as if it were real. Every empty state says what to do next. Every load has a loading state and an error state with a way to retry.
9. Accessibility: touch targets at least 48 dp; text follows the system size (`Text`/`Text.rich`, no `RichText`, no `FittedBox` on text); minimum text size 12 sp; `tooltip` on every `IconButton`; text contrast at least 4.5:1; colour is never the only signal; every chart has a text equivalent for screen readers; errors are live regions; section titles are headings for screen readers. Layouts hold at 390 wide and at 360x640, at text scale 1.0, 1.3 and 2.0 (use `test/test_utils/layout_harness.dart`).
10. Reuse, do not duplicate: `ErrorBanner`, `userMessageFor`, `confirmDestructive`, `pluralize`, `NumberStepper`, `formatCommaInt` and the other helpers in `lib/core/utils/date_formatting.dart`, `FakeBackend`, `session_volume`, `estimate_1rm`.
11. State: Riverpod and the repository pattern like `lib/features/cardio/`. Business logic lives in `lib/features/...`, not in widgets. Add every new provider that holds user data to `lib/features/auth/user_state_reset.dart`, with a two-user test.
12. Nothing uses `ref` or `context` after dispose. A double tap never sends two requests or pushes two screens.
13. Days are calendar days on the user's clock. In Dart use `parseWireDate`, `stripTime`, `stepCalendarDay` (never `subtract(Duration(days: 1))`). Times from the server are UTC: show them with `toLocal()`. In Python use `backend/services/dates.py`.
14. Python: native type hints, Pydantic v2, thin endpoints that hand work to a service when there is logic, `logging` not `print`, no swallowed exceptions.

## Process per batch

1. Read the batch brief and the code it names. Write the failing tests. Run them and keep the output.
2. Build it. Run everything in rule 2. Read your own diff against the brief and these rules.
3. Add one row to `docs/superpowers/notes/progress.md` under the heading "Workouts redesign, step 1 (2026-12)" (create it at the end of the file the first time, with the same four columns as the tables above it): batch, what changed, counts as you saw them, surprises. Keep the row short.
4. Commit with the message the batch brief gives. One commit per batch; review fix-ups are separate commits.
5. Final message: files changed (one line each), tests that failed first and now pass, counts as actually run, "Noticed, not fixed", and anything you could not do. Never claim something you did not run.

## Stop and ask (end your turn with the question, do not guess)

- A new migration, a missing column or unique key, anything live.
- A new dependency.
- A product decision the brief does not answer.
