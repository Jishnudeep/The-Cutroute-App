# Restyle batch 2b: large text fixes

Read `HANDOFF-agy-restyle.md` first. Two commits:
`test: cover the batch 2 look rules` and `fix: keep labels whole at 360 wide with 2x text`.

## Commit 1: rules no test catches

Each of these was broken by hand and every test still passed. Add a test that fails for it
(break the code to see it fail, then restore it).

1. Meal form: removing the check mark from the selected meal type chip passes. Color must not be
   the only signal: the selected chip shows the check, the others do not.
2. Routine editor, no exercises yet: turning the empty-state `Add exercise` into a second filled
   orange button passes. Make `orange_look_test.dart` fail on any screen it covers that shows more
   than one filled orange button at once (`FilledButton` with the accent fill, or a primary
   `KineticButton`). If an existing screen breaks that rule, report it and do not change the screen
   unless it is one of the two fixes above.
3. Workout feedback with sets logged: red on the "All out" label passes. No error color anywhere on
   that screen.
4. Workout feedback with no sets: an orange `Discard workout` button passes. It must be the red
   destructive style.

## Commit 2: large text

Rendered at 360 dp wide with 2x text, these are cut off or crowded. For each, write a test that
fails on the current code first. An overflow check alone will not catch them: check the text is
not truncated (`RenderParagraph.didExceedMaxLines`, no ellipsis or fade) or that neighbours do
not touch.

1. `workout_feedback_screen.dart`: the save button reads "Save & begin re...". Let the label wrap
   and the button grow. Same words.
2. `workout_feedback_screen.dart`: the 1 to 10 scale numbers run into each other
   ("0102030405..."). Give each a little space and let a number scale down only when it would not
   fit its slot. At 1x they stay 12 sp.
3. `meal_form_screen.dart`: the recent meal chips cut off the calories ("Skyr, almonds (300 kc").
   Let the chip label wrap.
4. Outlined buttons whose label takes two lines touch their own border ("Estimate from this
   description" on the meal form). Give the themed buttons some vertical padding (8) so wrapped
   labels have room. Buttons at 1x must look the same as now.

Do not change wording, layout at 1x, or behavior. Do not weaken or delete a test.

## Final message

Test counts, the commit hash, and anything you noticed and did not fix.
