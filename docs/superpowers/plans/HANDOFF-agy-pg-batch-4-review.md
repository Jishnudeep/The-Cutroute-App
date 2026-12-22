# Batch 4 review fixes

Read `HANDOFF-agy-progress.md` first. Commit message: `fix: month grid at large text, chart target labels, lift wording`. Its own commit, before batch 5. Do these six and nothing else.

Both views match their sketches at normal size. 582 server and 1,053 app tests and analyze pass here, and 16 of 19 deliberate breaks were caught. Write each test first and see it fail.

1. **Month grid at large text is broken.** At 360 wide, 2.0 text, the day numbers wrap one digit per line ("1" over "0") and spill out of their circles. Every day number stays on one line, inside its circle, at 360 and 390 wide, at 1.0, 1.3 and 2.0; shrink to fit if needed (`FittedBox` with scale down), never wrap or clip. The screen reader labels and 48 dp height stay. Test with Roboto, not Ahem.
2. **Target, goal and average labels cover the bars.** `MetricBarChart` prints the label inside the plot, over the bars ("Average 26.3K", "Target 2,100"). Take it out of the plot altogether and show it as a legend entry: a short dashed swatch (same dash and colour as the line) then the text.
   - Food: in the same legend row as "last 7 days" and "earlier", after them, worded "target 2,100" and "target 180 g".
   - Workouts, weekly totals: its own legend row between the chips and the chart, "average 26.3K" (and the same for sets and time).
   - Steps: the same, "goal 10,000".
   - The legend wraps at 360 wide and 2x text. Leave at least 12 px between chips and the chart or legend, also in Cardio mode, which has no legend.
   - The weight chart's label stays as it is.
3. **The middle date can sit under the wrong bar.** With 4 weekly bars, "7 Dec" (the second bar, a third of the way along) is printed in the middle of the axis. In a bar chart, the middle date is centred under its own bar, or left out. Never at a place that is not its bar's. 28 daily bars and 12 weekly bars should still show one. Test with 4, 12 and 28 bars.
4. **The Time axis reads as metres** ("300m"). Plot Time in hours, with the axis "0", "2 h", "4 h". The value on the last full week, the average and the footnote stay as they are.
5. **Lifts wording for the year chip.** "Not done in this year" and "1 session in this year" become "Not done in the last year" and "1 session in the last year".
6. **Three breaks that no test catches.** Add a test for each, make the break, watch it go red, restore:
   - the change text uses all of an exercise's sessions instead of only those inside the range (`final first = item.points.first;` in `lifts_list_logic.dart`): needs a lift with an older session outside the range;
   - the range is one day longer (`-(range.days)` instead of `-(range.days - 1)`): a session on the first day inside the range counts, the day before does not;
   - removing `ref.invalidate(workoutMonthCalendarProvider)` from `user_state_reset.dart`.

Run `flutter analyze` and the full `flutter test` suite after your last edit and report the counts.
