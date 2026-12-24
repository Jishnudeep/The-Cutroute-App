# Batch 4b: buttons with tall contents grew at normal text size

Read `HANDOFF-agy-restyle.md` first. One commit: `fix: keep button heights at normal text size`.

## The bug

`_buttonVerticalLabelPadding` in `lib/core/theme/orange_theme.dart` adds 8 dp above and below the
contents of every elevated, outlined and filled button at every text size. A button whose contents
are tall grows. Measured by rendering the same screen before step 4 and now:

- Progress, Weight tab, "Review my week" (`_ReviewWeekButton`, its own vertical padding of 12,
  a row with a 24 dp icon): 48 dp before, 60 dp now.
- The "Save" button on the log weight sheet at 2x text is also a little taller. That one is fine.

These screens were already approved, so at 1x they must look exactly as before.

## Fix

Add the room only above 1x text, as `_textButtonVerticalLabelPadding` already does. One function
for all four button themes is enough. The large-text fixes must still hold: all the existing
2x tests pass unchanged.

## Tests

- In the button padding group of `test/core/theme/orange_theme_contrast_test.dart`: at 1x, each
  of elevated, outlined and filled, with vertical padding 12 and a row holding a 24 dp icon, is
  48 dp tall. The existing test used short "Add" labels, so it could not see this.
- A screen check that "Review my week" on the Progress weight tab is 48 dp tall at 1x.

Show in your final message that you saw both fail before the fix.

## Also (comments only)

`number_stepper.dart` and `features/workouts/workout_orange_widgets.dart` still have doc comments
about "redesigned screens". The orange look is the whole app now; reword them. No code changes.

## Final message

The test count you got and the commit hash.
