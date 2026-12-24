# Batch 3: the workout logging screen

Read `HANDOFF-agy-workouts-redesign.md` first. Look at `workout-logging.png` and read `workout-logging.html` closely. Batch 2 built the theme (`orange_theme.dart`), the bar chart and `lib/features/lifts/`: reuse them. Commit message: `feat: redesigned workout logging`

## What must not change

Set logging (optimistic add, retry with the same client id, rollback), the rest timer (60 s, -15, +15, skip), finish, discard, the "Leave this workout?" dialog on back, resume, the steps (2.5 kg, 1 rep), the limits and the typed-value dialog. `active_workout_controller.dart` should need little or no change; its tests stay green unchanged. Where an old widget test looks for wording or layout that this brief changes (for example `FINISH`, `20.0`), update the finder, never weaken what it checks.

## Layout, top to bottom

1. Elapsed time centred (Bricolage), "Finish" as an outlined pill on the right. No close button, as today.
2. The numbered exercise chips as in the sketch (44 px circles inside 48 dp targets; current is cream, done is quiet with a check, the rest outlined), ending with the Overview button. Same semantics labels and keys as today.
3. Muscle group (small, sentence case), exercise name, and a "Graphs" button that opens `/lifts/:exerciseId` for this exercise. Coming back shows the same exercise, set, weight and reps, and the rest timer has kept counting. A long name wraps and does not push the button off screen. The old "Next: ..." line, "Last time: ..." pill and set dots go: the table replaces them.
4. **Set table** with headings "Set", "Last time", "Today". Rows: the larger of the target sets and the sets already logged. "Last time" is that set number from the previous session ("80 × 8"), "None" where there was none. A done row shows today's "82.5 × 8", a check icon, and "Best" when it applies. The current set is outlined and says "Now". Later rows leave Today empty. 0 kg shows as reps only ("8 reps"). After the last target set of the last exercise there is no "Now" row beyond the table unless the person logs an extra set; match how today's screen counts extra sets.
5. **Best:** the set's estimated one-rep max (same Epley formula as the server, `weight × (1 + reps / 30)`, weight itself for 1 rep) strictly beats every set from earlier completed sessions and every earlier set today. Never on the first time doing an exercise, never for 0 kg, and not until the history has loaded.
6. **Volume block:** "**1,238 kg** so far today" on the left, "2,320 kg last time" on the right, and under them bars for the last 8 completed sessions plus today (today orange), with the first date and "Today" under the ends. All in words for screen readers. When every set involved is 0 kg, show reps instead of kg. First time doing the exercise: the whole block is absent. It is also absent when text is enlarged (scale above 1.15) or the screen is short (less than 700 dp tall). The history comes from batch 2's lift history provider, watched per exercise: it never delays starting the workout, and while loading or after a failure the block and the "Best" marks are simply absent (a set can always be logged).
7. **Orange panel** pinned to the bottom, rounded top corners, the screen's only orange block: the rest row (timer icon, "0:42", "rest", "-15 s", "+15 s", "Skip"), absent when no rest is running; the weight row and the reps row, each with large outlined minus and plus buttons (about 72×56) and the big number with its unit between (tapping the number opens the same edit dialog); then the dark "Log set N" button, 60 high. Numbers without a trailing ".0". Give `NumberStepper` a panel appearance through a parameter (its default look is used elsewhere and must not change) so the semantics, keys and dialog are shared. Keep the key `rest-bar`.
8. A failed log shows the `ErrorBanner` with Try again just above the panel's button without hiding the button. The busy state keeps the button's size.

## Small and large text

9. "Log set N" is always on screen. At 1.0 on 360x640, the name, both steppers and Log set are visible without scrolling, resting or not; make the panel rows more compact on short screens (never under 48 dp). At 1.3 the same must hold as the existing layout test says. At 2.0 the two steppers may move into the scroll area above the pinned button (at most one scroll to reach them), and the numbers still grow with the text size.

## Also in the new look

10. The finish sheet, the discard confirmation, the leave dialog, the overview sheet, the typed-value dialog and the loading and error states of this screen use the orange theme (buttons orange where they were blue; discard stays clearly destructive). Behaviour unchanged. The rating screen after Finish is not part of this batch.

## Tests

Through the real screen: table contents for previous, none, fewer and more previous sets; Best (beats history, equals, first time, earlier set today, history failed); volume numbers and bars, first time, scale 1.3, short screen, bodyweight; Graphs and back keeps weight, reps, set and timer; panel with and without rest; log failure then retry; double tap; finish and discard still work from the new pill; layouts at 360x640 and 390x844 at 1.0/1.3/2.0 with rest running, a long name, 8 sets and 10 exercises; touch targets; screen reader labels; contrast on the orange panel.
