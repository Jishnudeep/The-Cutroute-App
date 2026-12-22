# Batch 2: the orange look, graphs, lift detail and past workout

Read `HANDOFF-agy-workouts-redesign.md` first. Read `HANDOFF-agy-wr-batch-1-server.md` for the server contract (it is built). Look at `progress-lift-detail.png` and `past-workout.png` and read their `.html`. Commit message: `feat: lift graphs and past workouts in the new look`

## Look

1. New `lib/core/theme/orange_theme.dart`: the colour tokens from the master brief, the text styles (Bricolage Grotesque for titles and big numbers, Inter for the rest), and a `ThemeData` built for them, plus a small widget that wraps a screen in it. Sheets and dialogs opened from a wrapped screen must get it too. Do not edit `AppColors`, `AppTypography` values or `AppTheme.darkTheme`.
2. Shared widgets that hard-code the old blue (`ErrorBanner`'s Try again, and any other you find in use on these screens) read the colour from `Theme.of(context)` instead, so it is identical on old screens and orange here. A test that an old screen still gets blue and a new one orange.

## Graphs

3. Reusable chart widgets (in `lib/core/widgets/`), drawn with `fl_chart`: a line chart with dots and a bar chart, both with a value label on the latest point, nice round y steps (for example 65 to 85 in fives; 0 to 3,000 in thousands), first, middle and last date under it ("6 Oct"), and one semantic label that says in words what it shows (what it is, how many sessions, first and latest value). Bars: earlier ones grey, the latest orange. They must work with 1 point, 2 points, all-equal values, decimals and 100+ points (bars get thinner, never overflow). Batch 3 reuses the bars in a small form without axes, so allow that.

## Lift detail: route `/lifts/:exerciseId`

4. The exercise name comes in `extra` (like `/ai-reviews/review`); without it redirect to `/workouts`. Nothing links to it yet: batch 3 adds the Graphs button.
5. `lib/features/lifts/`: models, repository (`GET /api/exercises/{id}/history?limit=500`), logic, providers (autoDispose family, added to `user_state_reset.dart`).
6. From top: back arrow and the exercise name; chips "4 weeks", "12 weeks" (default), "1 year" (selected is cream, and marked selected for screen readers); the orange lead card; "Heaviest weight" (line, "Top set each session, in kg"); "Volume" (bars, "Weight × reps each session, in kg"); "Recent sessions". Two separate charts, never two scales on one. The range is calendar days back from today: 28, 84, 365.
7. Lead card, all from the sessions in the range: best estimated one-rep max in whole kg; under it "estimated one-rep max, up 13 kg in 10 weeks" only when the best session is also the latest one and beats the first one in the range by at least 1 kg (weeks = whole weeks between those two, "1 week"; under one week drop the "in ..." part); otherwise when the best is not the latest, "best estimated one-rep max, on 1 Dec"; otherwise "best estimated one-rep max". Then heaviest weight, most volume, and the number of sessions.
8. Recent sessions: newest first, at most 10. First line the sets ("80 kg × 8, 8, 7, 6"; when weights differ, group neighbours: "80 kg × 8, 8; 75 kg × 7"), second line "15 Dec, 2,320 kg in total" (add the year if not this year). "Best" badge (orange outline, the word) where `is_pr`.
9. **Bodyweight** (every set in the range is 0 kg): no weight or volume charts. Instead "Most reps in a set" (line) and "Total reps" (bars); lead card: most reps in a set, most reps in a session, sessions; rows "12, 10, 8 reps" and "15 Dec, 30 reps in total". A mix of 0 kg and weighted sets counts as weighted.
10. Weights show without a trailing ".0" ("80", "82.5"). Volumes are whole kg with commas.
11. States: loading (placeholders, not a bare spinner on black); error with Try again; no sessions ever: "Log a workout to see your lifts"; none in the chosen range but some older: say so and tell the person to pick a longer range (chips stay).

## Past workout: route `/workout/:id`

12. `lib/features/workouts/`: a detail model and repository call for `GET /api/workouts/{id}`, logic, an autoDispose family provider (in `user_state_reset.dart`).
13. From top: back arrow and the routine name ("Workout" when null); "Tuesday 15 December, 17:40 to 18:42" (local time; only the start when there is no end; add the year if not this year); orange lead card with kg lifted, "lifted in this workout", sets, "62 min" training, "8 of 10" "effort, very hard" (server label in lower case; the whole column is left out without feedback); "Exercises" card, one row per exercise in order: name, sets string as in item 8, "Best" when its id is in `record_exercise_ids`, its volume on the right; "Your note" card with a lock icon, the note, and "Only you can see this. It is never sent to AI reviews." only when there is a note.
14. Nothing weighted at all: the lead number is total reps ("reps in this workout"), and rows of 0 kg exercises show reps on the right ("30 reps"). No "0 kg" anywhere for bodyweight.
15. No sets: "No sets were logged in this workout." and no zero-filled card. A 404: "This workout is no longer here." with a button back to Workouts, no Try again. Other errors: Try again.
16. At large text the three figures in the lead card and the "Best" plus volume in a row wrap instead of squeezing.

## Opening it from the Workouts calendar

17. In `WorkoutCalendarStrip`, trained days are buttons (at least 48 dp wide and tall, so adjust the chip size; keep the strip's look and its scroll-to-today). Screen readers: "Tuesday 9 December, workout done", button. Days without a workout do nothing. Under the strip, when the month has a trained day: "Tap a marked day to see that workout."
18. On tap: load history (`GET /api/workouts/history?days=62`), take that day's completed sessions. One: open it. Several: a bottom sheet "Which workout?" listing routine name, start time and minutes, newest last; tap opens that one. None: "That workout is no longer here." and reload the calendar. Failure: a snack bar "Couldn't open that day. Check your connection." with "Try again". While loading show it on the tapped chip; a second tap does nothing. If the person has left the tab meanwhile, do not push anything.
19. The calendar must show a workout finished just now when the person returns to Workouts (check whether it already does; fix if not).

## Tests

Logic unit tests (ranges including a day boundary, lead card wording in each case, set grouping, bodyweight, totals). Through the real router with `FakeBackend` (teach it the three endpoints, with failures and held requests): calendar tap with one, two and zero sessions and a failure; past workout full, no feedback, no note, bodyweight, 404, error then retry; lift detail ranges, empty, out of range, error then retry, no extra redirects; sign-out with a held request shows nothing of the first person. Layout at 360x640 and 390x844, 1.0/1.3/2.0, both screens with long names. Semantics: headings, chart labels, chip selected state, calendar buttons. Contrast of every new colour pair used for text.
