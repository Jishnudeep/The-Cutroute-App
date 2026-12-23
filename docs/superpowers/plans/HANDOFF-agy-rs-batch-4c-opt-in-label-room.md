# Batch 4c: take the button label padding out of the theme

Read `HANDOFF-agy-restyle.md` first. One commit: `fix: add label room only on buttons that wrap`.

## The bug

`_buttonVerticalLabelPadding` is set as `foregroundBuilder` on all four button themes in
`lib/core/theme/orange_theme.dart`, so it changes every button in the app above 1x text. On screens
that were already approved this makes buttons taller (Today, Recovery, the log weight sheet) and, on
workout logging at 360x640 and 2x text, it cuts off the bottom of the "Log set 3" label because that
button has a fixed height. 4b only fixed 1x.

Checked: with the four `foregroundBuilder:` lines removed, the approved screens render exactly as
before the restyle of the older screens. Only three tests then fail, and they show who really needs
the room: the workout feedback save button, the meal form's wrapped outlined buttons, and the
theme-level wrapped `TextButton` test.

## Fix

- Remove `foregroundBuilder` from all four button themes.
- Make the function public under a clear name (for example `roomForWrappedLabel`), still adding
  nothing at 1x, and set it in `style:` only on buttons whose label wraps.
- Find those buttons: go through every screen restyled in step 4 (tabs, forms, profile, AI reviews,
  sign-in and setup, sheets and dialogs) at 360x640 and 2x text. A button whose label takes two or
  more lines needs it. Do not add it to any button on Today, Progress, Recovery, workout logging,
  past workout, lift detail or the food screens.
- A `style:` passed to a button merges with the theme, so set only `foregroundBuilder` there, or
  add it to the style that button already has.

## Tests

- New, and seen failing before the fix: on workout logging at 360x640 and 2x text, the "Log set N"
  label is drawn at its full height (not squeezed by the button).
- New: no button theme in `OrangeTheme.data` sets a `foregroundBuilder`.
- The theme-level wrapped `TextButton` test now applies the public function in that button's
  `style:`. Its assertions stay the same.
- The feedback and meal form 2x tests pass unchanged.
- For each other button you give the room to, a 2x test that its wrapped label keeps at least
  8 dp above and below.

## Final message

List every button you added the room to, the test count and the commit hash.
