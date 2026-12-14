# Handoff to agy: Nutrition and Cardio tabs (master brief)

Read this first, then the batch brief you are given (`HANDOFF-agy-nc-batch-N-*.md` in this folder). These rules apply to every batch. You write all the code; a director session reviews every diff and sends you back with fixes.

## What we are building

The Nutrition and Cardio tabs show a "Coming soon" page today. Replace both with real screens backed by the FastAPI backend, plus a meal estimate from a photo or a short text. AI Reviews stays "Coming soon": do not touch that screen, its route or its data.

## Source of truth

- `docs/superpowers/specs/2026-10-22-cutroute-product-review-design.md`: D2, D4, gap 3, gap 4, gap 5, sections 7, 8, 11 (item 2) and 12.
- `backend/migrations/001_initial_schema.sql` and `006_cutroute_data_model.sql`: the live columns and limits. **Migration 006 is already applied. No new migration may be written.** If you need a column that does not exist, STOP and say so.
- `CLAUDE.md` and `.claude/CLAUDE.md`: coding standards (ignore the Repowise tool instructions; those tools do not exist here).

## Where you work

- Only `D:\Gen AI Projects\CutRoute\.claude\worktrees\nutrition-cardio-tabs-0434fc`, branch `claude/nutrition-cardio-tabs-0434fc`. Do not switch branches, do not touch any other checkout.
- Flutter commands run from `cutroute-ui/`. Flutter is at `C:\src\flutter\bin`.
- Backend tests run from the repo root of this worktree: `uv run --project backend pytest backend/tests -q`.
- Baseline before batch 1: backend 145 passed; `flutter analyze` 0 issues; `flutter test` 460 passed.
- `flutter pub get` rewrites line endings in `cutroute-ui/{linux,macos,windows}/flutter/generated_*` files. Never stage those unless a batch adds a plugin and the content really changed.

## Rules (every batch)

1. **Tests first.** Write the failing test, run it, see it fail for the stated reason, then write the code. The director reverts fixes to check tests go red, so a test that cannot fail is rejected. Flutter tests go through the real user path (build the real screen, tap the real button, type in the real field). Backend tests go through the HTTP client fixture.
2. `flutter analyze` 0 issues, `flutter test` all green, backend pytest all green. Run `dart format` on the files you touched.
3. **No new dependencies** except `image_picker` (batch 3 only). The backend uses the pinned `httpx`. If you think you need another package, STOP and say so.
4. Never open, read, write or print `backend/.env`. Never run anything in `backend/scripts/`. No live Supabase, Gemini or other network calls: tests use fakes and `httpx.MockTransport`. Never print or log keys, tokens, photos or what the user typed.
5. Do not push. Do not switch branches. Do not use `git add -A` or `git add .`; stage files by name. Never amend or rebase existing commits. No `git stash`, `git reset`, `git clean`, `git checkout -- .`.
6. Stay inside the batch. List other problems under "Noticed, not fixed" in your final message.
7. Plain-language copy for people who are not technical and not fitness experts. No jargon, no raw exception text, no marketing words, correct singular/plural (`pluralize`).
8. **No invented numbers.** Every number on screen comes from the user, the server or a labelled estimate. If a target is missing, do not show one. Every empty state says what to do next. Every async action has a loading state and an error state with a way to retry, and typed values survive a failure.
9. Accessibility: touch targets at least 48 dp; text follows the system size (`Text`/`Text.rich`, no `RichText`, no `FittedBox` on body text); `tooltip` on every `IconButton`; every field named for screen readers; `Semantics` on custom controls; colour is never the only signal; contrast at least 4.5:1. Layouts hold at 360x640 and text scale 1.0, 1.3 and 2.0 (use `test/test_utils/layout_harness.dart`: `pumpAtScale`, `expectNoOverflow`, `expectMinTapTarget`). Minimum text size 12 sp.
10. Reuse, do not duplicate: `ErrorBanner`, `userMessageFor`, `confirmDestructive`, `pluralize`, `KineticButton`, `KineticInput`, `KineticCard`, `KineticBottomNav`, `ChoiceTile`, `parseDecimal`/`parseWholeNumber`, `generateUuidV4`, `FakeProfileRepository`, `FakeBackend`. If a shared widget needs an accent colour, add an optional parameter whose default keeps today's look.
11. Colours: sage (`AppColors.secondary` family) for nutrition, coral (`AppColors.tertiary` family) for cardio. No glow shadows, no gradient text, no side stripes, no all-caps tracked labels over every section, no remote images.
12. State: Riverpod and the repository pattern like `lib/features/profile/` and `lib/features/routines/`. Put business logic (totals, limits, hints, date maths) in `lib/features/...`, not in widgets. Add every new provider that holds user data to `lib/features/auth/user_state_reset.dart`, with a two-user test that signs out and signs in as someone else.
13. Days are calendar days on the user's clock. In Dart send dates as `yyyy-MM-dd` built from local year, month and day (never `toUtc()`, never `toIso8601String()` on a day; step days with `DateTime(y, m, d - 1)`, not `subtract(Duration(days: 1))`, because of daylight saving). In Python use timezone-aware datetimes and `backend/services/dates.py`.
14. Python: native type hints, Pydantic v2, thin endpoints that hand work to a service when there is logic, `logging` not `print`, no swallowed exceptions, no broad `except Exception` unless it re-raises or is at a boundary and logs the type only.

## Process per batch

1. Read the batch brief and the code it names. Write the failing tests. Run them and keep the output.
2. Build it. Run everything in rule 2. Read your own diff against the brief and these rules.
3. Add one row to `docs/superpowers/notes/progress.md` under the heading "Nutrition and Cardio (2026-12)" (create it at the end of the file the first time, with the same four columns as the tables above it): batch, what changed, counts as you saw them, surprises.
4. Commit with the message the batch brief gives. One commit per batch; review fix-ups are separate commits.
5. Final message: files changed (one line each), tests that failed first and now pass, counts as actually run, "Noticed, not fixed", and anything you could not do. Never claim something you did not run.

## Stop and ask (end your turn with the question, do not guess)

- A new migration, a missing column, anything live.
- A new dependency other than `image_picker`.
- A product decision the brief does not answer.
