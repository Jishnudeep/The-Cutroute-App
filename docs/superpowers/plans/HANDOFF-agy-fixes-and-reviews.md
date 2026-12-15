# Handoff to agy: leftover fixes and the AI Reviews tab (master brief)

Read this first, then the batch brief you are given (`HANDOFF-agy-fr-batch-N-*.md` in this folder). These rules apply to every batch. You write all the code; a director session reviews every diff and sends you back with fixes.

## What we are building

1. The problems the Nutrition and Cardio round listed but did not fix (batches 1 to 3).
2. The AI Reviews tab, the last one that still shows "Coming soon" (batches 4 and 5).
3. A README that matches the app, and a last pass over the whole branch (batch 6).

## Source of truth

- `docs/superpowers/specs/2026-10-22-cutroute-product-review-design.md`: section 2 (anti-goals), D5, gaps 4 and 5, section 9.
- `backend/migrations/001`, `005` and `006`: the live columns, limits and unique keys. All are applied. **No new migration may be written.** If you need a column or a unique key that does not exist, STOP and say so.
- `CLAUDE.md` and `.claude/CLAUDE.md`: coding standards (ignore the Repowise tool instructions; those tools do not exist here).

## Where you work

- Only `D:\Gen AI Projects\CutRoute\.claude\worktrees\fixes-and-ai-reviews-88629e`, branch `claude/fixes-and-ai-reviews-88629e`. Do not switch branches, do not touch any other checkout.
- Flutter commands run from `cutroute-ui/`. Flutter is at `C:\src\flutter\bin`.
- Backend tests run from the repo root of this worktree: `uv run --project backend pytest backend/tests -q`.
- Baseline before batch 1: backend 363 passed; `flutter analyze` 0 issues; `flutter test` 636 passed.
- `flutter pub get` rewrites line endings in `cutroute-ui/{linux,macos,windows}/flutter/generated_*` files. Never stage those.

## Rules (every batch)

1. **Tests first.** Write the failing test, run it, see it fail for the stated reason, then write the code. The director reverts fixes to check tests go red, so a test that cannot fail is rejected. Flutter tests go through the real user path (build the real screen, tap the real button, type in the real field). Backend tests go through the HTTP client fixture.
2. `flutter analyze` 0 issues, `flutter test` all green, backend pytest all green. Run `dart format` on the files you touched, and only those.
3. **No new dependencies**, in Dart or Python. If you think you need one, STOP and say so.
4. Never open, read, write or print `backend/.env`. Never run anything in `backend/scripts/`. No live Supabase, Gemini or other network calls: tests use fakes and `httpx.MockTransport`. Never print or log keys, tokens, photos, prompts, or what the user typed or logged.
5. Do not push. Do not switch branches. Do not use `git add -A` or `git add .`; stage files by name. Never amend or rebase existing commits. No `git stash`, `git reset`, `git clean`, `git checkout -- .`.
6. Stay inside the batch. List other problems under "Noticed, not fixed" in your final message.
7. Plain-language copy for people who are not technical and not fitness experts. No jargon ("RPE", "BMI", "macros split"), no raw exception text, no marketing words, correct singular/plural (`pluralize`). No em dashes in copy.
8. **No invented numbers.** Every number on screen comes from the user, the server or a labelled estimate. If something is missing, say so; do not show a zero or a default as if it were real. Every empty state says what to do next. Every async action has a loading state and an error state with a way to retry, and typed values survive a failure.
9. Accessibility: touch targets at least 48 dp; text follows the system size (`Text`/`Text.rich`, no `RichText`, no `FittedBox` on body text); `tooltip` on every `IconButton`; every field named for screen readers; errors are live regions; colour is never the only signal; contrast at least 4.5:1. Layouts hold at 360x640 and text scale 1.0, 1.3 and 2.0 (use `test/test_utils/layout_harness.dart`). Minimum text size 12 sp.
10. Reuse, do not duplicate: `ErrorBanner`, `userMessageFor`, `confirmDestructive`, `pluralize`, `KineticButton`, `KineticInput`, `KineticCard`, `KineticBottomNav`, `ChoiceTile`, `parseDecimal`/`parseWholeNumber`, `generateUuidV4`, the helpers in `lib/core/utils/date_formatting.dart`, `FakeProfileRepository`, `FakeBackend`, the profile validators.
11. State: Riverpod and the repository pattern like `lib/features/cardio/`. Business logic lives in `lib/features/...`, not in widgets. Add every new provider that holds user data to `lib/features/auth/user_state_reset.dart`, with a two-user test that signs out while a request is held and signs in as someone else. In Riverpod 3 `ref.mounted` stays true after `invalidate` until the rebuild, so late answers need the `_active` guard that `CardioController` uses.
12. Nothing uses `ref` or `context` after dispose: capture what a late answer needs before the `await`. A double tap never sends two requests. A pop after saving closes the thing that was saved, nothing else.
13. Days are calendar days on the user's clock. In Dart use `formatWireDate`, `stripTime` and `stepCalendarDay` (never `toUtc()`, never `subtract(Duration(days: 1))`). In Python use `backend/services/dates.py` (`get_user_timezone`, `today_in`, `utc_now`).
14. Python: native type hints, Pydantic v2, thin endpoints that hand work to a service when there is logic, `logging` not `print`, no swallowed exceptions, no broad `except Exception` unless it re-raises or is at a boundary and logs the type only.

## Process per batch

1. Read the batch brief and the code it names. Write the failing tests. Run them and keep the output.
2. Build it. Run everything in rule 2. Read your own diff against the brief and these rules.
3. Add one row to `docs/superpowers/notes/progress.md` under the heading "Leftover fixes and AI Reviews (2026-12)" (create it at the end of the file the first time, with the same four columns as the tables above it): batch, what changed, counts as you saw them, surprises. Keep the row short: what changed, not every file.
4. Commit with the message the batch brief gives. One commit per batch; review fix-ups are separate commits.
5. Final message: files changed (one line each), tests that failed first and now pass, counts as actually run, "Noticed, not fixed", and anything you could not do. Never claim something you did not run.

## Stop and ask (end your turn with the question, do not guess)

- A new migration, a missing column or unique key, anything live.
- A new dependency.
- A product decision the brief does not answer.
