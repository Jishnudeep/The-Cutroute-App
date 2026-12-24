# Batch 5 review: fixes

Commit 375427e was reviewed. Analyze is clean and 1,076 app tests pass. Fix the points below in one commit: `fix: batch 5 review, step goal editing, review button place and quota tests`.

Read `HANDOFF-agy-progress.md` first. Its limits apply. Work test first: each test below must fail for the stated reason before you make it pass.

## 1. Editing the step goal breaks on a comma

The dialog pre-fills `10,000`. Adding a zero gives `10,0000`, which `parseStepsInput` rejects, so a user editing the number in place gets an error for a valid goal. Pre-fill plain digits (`10000`). Keep commas in the row on Profile and keep accepting a typed `12,000`.

Test: open the dialog with a goal of 10000, the field reads `10000`; appending `0` and saving stores 100000.

## 2. "Review my week" splits the Weight view

It sits between the headline card and the trend chart. The sketch `.impeccable/mocks/progress/progress-weight.png` has nothing between them. Move it to directly below the "Trend change over" card and above the weigh-in history. The empty state stays as it is.

Test: in a view with data, the button is lower on screen than the "Trend change over" card.

## 3. One rule for disabled review rows

`disabledByQuota: state.isOutOfQuota && xToday == null` is written three times in `ai_reviews_hub_screen.dart`. Pass `state.isOutOfQuota` to `_ActionRowCard` and let the card decide, using its own `existingToday`, that a ready row stays enabled.

Test: at 0 left, with today's daily workout review and today's weekly review both ready, each of those two rows opens its review.

## 4. Missing tests for the remaining count

I removed each of these lines and every test still passed. Add a test that fails for each:

- `unawaited(loadQuota())` after a successful create in `review_providers.dart`. Start at 7, create a review, have the fake server report 6, go Back: the screen says "6 of 10 left today".
- the same call after a successful redo. Redo from the review detail screen, go Back: the screen shows the new number.

Make the fake backend lower its own remaining count on a successful create and redo, so the tests do not have to set it by hand.

## Before you finish

Run `uv run --project backend pytest backend/tests -q`, `flutter analyze` and `flutter test`, and give the real counts. Never stage the `generated_*` files.
