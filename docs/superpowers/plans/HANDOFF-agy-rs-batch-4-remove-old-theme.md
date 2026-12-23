# Batch 4: remove the old theme

Read `HANDOFF-agy-restyle.md` first. One commit: `refactor: remove the old theme`.

Nothing on screen may change in this batch. Every color keeps its exact value.

## Code

1. In `lib/core/theme/orange_theme.dart`, give `OrangeColors` its own `error`, `errorContainer`
   and `onError`, with the values they have today in `AppColors` (`0xFFFFB4AB`, `0xFF93000A`,
   `0xFF690005`). Use them in the `ColorScheme` there, in `confirm_destructive.dart` and in
   `workout_feedback_screen.dart`.
2. Delete `lib/core/theme/colors.dart` and `lib/core/theme/typography.dart`.
3. Fix the doc comments in `orange_theme.dart` that still say the orange look is only for the four
   redesigned screens. It is the app's theme. Keep `OrangeThemeScope` and the two `showOrange*`
   helpers.

## Tests

- `test/core/theme/palette_contrast_test.dart` checks the deleted palette. Port it, do not delete
  it: the same kind of table for the pairs the app really draws. At least `text`, `textSecondary`
  and `accent` on `background`, `card`, `raised` and `navBar` (4.5:1); `onAccent` on `accent`
  (4.5:1); `error` on `background`, `card`, `raised` and `errorContainer` (4.5:1); `onError` on
  `error` (4.5:1); `outline` on `background`, `card` and `raised` (3:1). If a pair really fails,
  do not lower the limit: report it. Keep both screen widget tests in that file; the welcome logo
  icon is now on solid `accent`.
- In the other tests that import `colors.dart`, use the matching `OrangeColors` token, with the
  same strictness. Where a test measures contrast against the old background, measure against the
  surface actually behind that widget.
- `test/flows/orange_look_test.dart` lists the old palette as literal values to catch it coming
  back. Keep that list.
- New `test/core/theme/old_look_guard_test.dart`, reading the `.dart` files under `lib/` from
  disk. It fails, naming file and line, if any of them: imports `theme/colors.dart` or
  `theme/typography.dart`; mentions `manrope` in any case; builds a `Color(0x...)` or
  `Color.fromARGB` / `Color.fromRGBO` literal outside `lib/core/theme/orange_theme.dart`; or uses
  a `Colors.` member other than `transparent` and `black`. Show in your final message that you saw
  it fail on a planted line.

- A gap found in review of batch 3: shrinking the "Sign up" link on the sign-in screen to 20 dp
  passed every test. In `test/layout/signin_setup_layout_test.dart`, check that every tap target
  on each sign-in and setup screen is at least 48 by 48 dp (`meetsGuideline(
  androidTapTargetGuideline)` or an equivalent size check), at 1x. Show in your final message that
  you saw it fail with that link shrunk. If a real screen fails it, fix the screen and say so (the
  only allowed visible change in this batch).

## Final message

The test count you got, the commit hash, and anything that still looks or reads like the old
design that you noticed and did not change.
