# Batch 3 review: fix these before batch 4

Read `HANDOFF-agy-workouts-redesign.md` first. The director ran the checks (backend 511 passed, analyze clean, flutter test 866 passed), read the diff, and rendered the real screens to PNG with the real fonts. The layouts match the sketches closely. These are the faults. The first one is serious: the tests passed while the screen was unreadable, because clipped and colliding text raises no overflow error. Commit message: `fix: batch 3 review fixes`

## Set table at large text (`active_workout_screen.dart`)

1. At 360x640, text scale 2.0: the headings are cut in half and read "Se Last Today", and the columns collide ("80 × 8 82.5 × 7" with no space, "80 × 7Now"). At scale 1.3 the bottom of "Today" is cut off. Causes: fixed column widths (40 and 96) and a fixed height on the heading row.
   Fix: nothing in the table may have a fixed height, and columns must never touch or clip. Up to scale 1.3 keep the three columns, with widths that grow with the text and the heading row sized by its content; "82.5 × 8" and "Best" should stay on one line at 1.3 on 360 wide if they fit. From scale 1.6 drop the heading row and draw each row as the set number with two lines beside it, "Last 80 × 8" and "Today 82.5 × 8" (with "Best" and the check), with the same screen reader label as now.
   Tests: at 360x640 and 390x844, scale 1.0, 1.3 and 2.0, assert that in every row the rectangles of the set number, last time and today texts do not overlap, keep at least 4 dp between them, and that each heading's rendered height is at least its text's height (not clipped).

## Smaller

2. The orange panel adds 20 dp on top of the bottom safe area, so on an iPhone with a home indicator it has a large empty strip. Use the larger of the two (`SafeArea(minimum: ...)`), not the sum.
3. The Graphs button's icon should be `Icons.query_stats` (the sketch shows a line over bars).

## Charts (`metric_charts.dart`, seen on lift detail)

4. The bold latest value floats in the top right corner, far from the point it names. Put it directly above the latest point (line) or bar, as in `progress-lift-detail.png`, kept inside the chart's edges at every width and text scale. Test its position against the data: when the latest value is well below the maximum, the label sits next to it and not at the top.
5. The top and bottom gridlines are missing (fl_chart does not draw lines at the minimum and maximum). The sketch has lines at 65 and 85, and at 0 and 3,000. Draw them.

## Past workout

6. At 390 wide, scale 1.0, "effort, very hard" wraps to two lines; in the sketch it is one. Give the third column more room (for example flex 5, 5, 6 in `OrangeHeroStatsRow`, or content-sized columns) without making lift detail's "2,320 kg" wrap. Test at 390x844 that both labels and values are one line each.

## One rule with no test

The director broke 14 rules by hand; 13 were caught. 7. With the button's `onPressed` always set, every test still passed (the controller's own guard hides it). Test: hold the log request, then expect the button to be disabled, to show the progress indicator and to keep its size; release it and expect "Log set 2".
