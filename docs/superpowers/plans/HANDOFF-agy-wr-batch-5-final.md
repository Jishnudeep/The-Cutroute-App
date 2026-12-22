# Batch 5: review fixes and last pass

Read `HANDOFF-agy-workouts-redesign.md` first. The director ran batch 4 (511 backend tests, 909 Flutter tests, analyze clean), rendered every screen of this step with the real fonts and compared them with the sketches. Fix the items below, each with a test that fails first. Two commits: `fix: batch 4 review fixes`, then `docs: redesign step 1`.

## Type in the orange look

1. The orange text styles inherit Material's letter spacing (0.25 and similar) from the ambient text style, so text is wider than in the sketches. Set `letterSpacing: 0` on every `OrangeTypography` style that has none of its own, and make sure buttons, chips and fields in the orange theme do the same. At 390 wide, scale 1.0, this row must fit on one line: "Trained yesterday, effort 8 of 10" and "Ready Thursday". In `_StillRecoveringRow` the ready day stays on the right even when the trained line has to wrap.
2. Workout logging, 390x844 at 1.0: the "Last time" heading now wraps into "Last / time" (a regression from the batch 3 fixes: the column is measured from the values, or without the style that is really drawn). The headings "Set", "Last time" and "Today" are each one line at every width and scale that shows them.
3. 360 wide, scale 2.0: big numbers and headlines break badly. "6,257 kg" wraps into "6,257 / kg" on the past workout screen, and the Recovery headline breaks inside a word ("shoulder / s"). A big number with its unit stays on one line, shrinking only as far as needed (every `heroNumber` use). A headline never breaks inside a word: shrink it until the longest word fits, and no further. Test both with a long case ("12,480 kg", "Train hamstrings and shoulders").

## Recovery

4. The screen reader regions of the body map are wrong: each muscle's region is one rectangle around all its shapes, so Traps, Forearms and Calves stretch across both figures, and Forearms covers the lower back. No region may contain the centre of another muscle's shape. Use separate regions (per figure, and per side where needed) with the same label and action. Test that rule over every region.
5. The Workouts tab card that opens this screen still says "Recovery estimate"; the screen is now "Recovery". Rename the card to "Recovery" and update the tests that look for it.

## Recovery rules with no test

The director broke 19 recovery rules by hand; 16 were caught. Add a test for each of the other three; every test stayed green with the line changed.

6. History is asked for with `days: 365` (changed to 30, nothing failed): someone whose last workout was two months ago still gets the routine after it.
7. Returning from a workout started or resumed here reloads recovery (removing `ref.invalidate(muscleRecoveryProvider)` from the return handler failed nothing).
8. A tap just outside a small muscle still picks it (`maxSlack = 0` failed nothing): tap a few dp off front Traps, outside its path, and expect "Traps"; tap far from any muscle and expect the selection unchanged.

## Last pass (second commit)

- Read the whole diff `git diff 83ec2a3..HEAD -- cutroute-ui/lib backend` once more. Remove dead code and unused files left over from the old screens (old widgets, providers, colours that nothing uses now), leftover `print(`, `TODO`, mocks, text under 12 sp and hard-coded colours outside the theme files. Do not remove anything still used by screens outside this step.
- `README.md`: the Workouts bullet also mentions lift graphs, past workouts (notes shown only to their owner) and what the Recovery screen offers. Change only what this step made untrue or missing.
- `docs/superpowers/notes/progress.md`: one row for this batch.

Do not stage the `generated_*` files. Finish with the final message the master brief asks for.
