# Batch 3: Next and Logged today

Commit message: `feat: Today's Next and Logged today`. No new server endpoint. Match `today.html` for sizes and spacing.

## First, its own commit: two weak tests

Commit message: `test: tighten the empty-workout discard tests`. In `test/flows/empty_workout_discard_flow_test.dart`, no code change:

- Removing `ref.invalidate(workoutCalendarProvider)` still passes, because the month calendar's reload also raises the query count. Count the current month's (`2026-12`) requests on their own.
- Removing the `_isDiscarding || _isConfirmingDiscard` guard in `_confirmAndDiscardEmptyWorkout` still passes, because the test only double-taps "Try again". Double-tap the "Discard workout" button and expect one dialog.

Break each line by hand, see the test fail, restore it.

## Next

Shown on today only, under the status card, with the heading "Next". No row shows a time. Order:

1. **Resume** - only when a workout is in progress. Always first.
2. **Weigh in** - only until there is a weigh-in dated today. Second line "Last: 82.4 kg yesterday" (or the date; nothing if never weighed). Button "Log" opens the log-weight sheet.
3. **Workout** - none if a workout is in progress (row 1 covers it) or one was completed today. Otherwise the routine from `pickNextRoutine` with a "Start" button, second line "6 exercises" plus ", all muscles ready" or ", chest is 47% recovered" (the least recovered of the routine's muscles that have an estimate and are not ready). No estimate for any of them, or recovery fails to load: "6 exercises" only. No routine with exercises: "Build a routine", which opens the routine editor.
   Start and Resume use `startRoutineWithConflictCheck`, `showUnfinishedWorkoutDialog` (orange) and `pushActiveWorkoutRoute`, as Recovery does. A double tap must not start two workouts.
4. **Meal** - one row. Title is the type from `suggestedMealTypeForTime`. Second line "640 kcal and 62 g protein left" using the same budget rule as the status card; over budget "120 kcal over, 62 g protein left"; no targets, no second line. "Add" opens the meal form with that type preset (add an optional preset type to `MealFormArgs`). Under it, up to two chips for the two most recent meals (`GET /api/meals/recent`). A chip opens the form **already filled in** (repeat mode, today, this row's meal type). It never saves by itself.
5. **Steps** - "6,240 steps", "3,760 to your goal of 10,000", a bar, "Add". Past the goal: "Goal of 10,000 reached". No goal: the count only. Nothing logged: title "Steps", second line "Goal 10,000" (or nothing). "Add" opens the steps sheet the Cardio tab uses; move it out so both use it, and give it the date to save to.
6. **Review my day** - title "Review my day", second line "AI reviews of today's workout and meals". Opens `/ai-reviews`. It requests nothing by itself. **From 18:00** it is the screen's most prominent action (filled orange button) and Start becomes outlined. Before 18:00 it is a quiet row.

## Logged today

Heading "Logged today" ("Logged" on a past day). Compact rows in time order, time on the left in the phone's time format, local time.

| Row | Time | Title | Second line | Tap |
|---|---|---|---|---|
| Weigh-in | weight `created_at` | "82.4 kg" | today: "Trend 82.7, down 0.5 kg a week" (from `/api/weight/trend`; leave out what is missing). Past day: "Trend 82.9" from that day's trend point | log-weight sheet for that day |
| Meal | `logged_at`, else `created_at` | "Breakfast, 520 kcal" ("Meal, ..." without a type) | name, "42 g protein". An "Estimate" tag when the values came from a photo or text estimate | meal edit |
| Workout | `start_time` | routine name, else "Workout" | "16 sets, 52 min, effort 7", leaving out what is missing | `/workout/:id` |
| Cardio | `created_at`, **only when that is on the session's own date**, else no time | "Running, 30 min" | intensity, distance, kcal, leaving out what is missing | Cardio tab |

- Rows without a time go last.
- `/api/workouts/history` already leaves out empty workouts, so one never hides the workout slot and never shows here. Test that through the screen.
- Completed sessions only for workouts. Sets and effort come from `GET /api/workouts/{id}`; if that fails, show the row without them.
- Weigh-ins for past days need `GET /api/weight?days=N` (add it to the weight repository).
- Today with nothing logged: the whole section is hidden. A past day with nothing: "Nothing logged on this day."

## The log-weight sheet for a day

`showLogWeightSheet` takes an optional date (default today). For another day it prefills that day's weight, or the last one before it, and names the day. **Saving an older day must not change the profile's current weight when a newer weigh-in exists.** Test both directions.

## Rules for both sections

- Each source (meals, weight, workouts, cardio, steps, routines) loads and fails **on its own**, with `ErrorBanner` and Try again. A meal failure still shows the workout and weight rows.
- Coming back from anything opened here reloads what it changed. After saving from Today, the matching tab or Progress view shows it too (test meal to Nutrition, weight to Progress, steps to Cardio).
- Pull to refresh reloads everything. Midnight moves Next and the log with the day.
- State cleared on sign-out, with a two-user test.
- Screen readers: "Next" and "Logged today" are headings; each row reads as one sentence with its time and action.
- 48 dp targets, 12 sp minimum, 360 wide at 2x text with nothing cut off (chips may wrap). No streaks, scores or invented times.

## Tests (first, through the real app and router)

Cover each row and each rule above with a fixed clock, including 17:59 against 18:00, a finished workout hiding the slot, a workout in progress, no routines, a cardio session logged for another day, the meal type preset at each time of day, a chip opening a filled form without saving, a double tap on Start, and every source failing alone.

## Final message

The test counts you actually got, the commit hash, and anything you noticed and did not fix.
