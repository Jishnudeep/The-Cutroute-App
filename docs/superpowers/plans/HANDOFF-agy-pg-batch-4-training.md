# Step 2, batch 4: the Workouts and Lifts views

Read `HANDOFF-agy-progress.md` first. Commit message: `feat: workouts and lifts views in Progress`

Sketches: `.impeccable/mocks/progress/progress-workouts` and `progress-lifts` (`.png` and `.html`). They replace the two placeholders. Contracts: batch 1, sections 3 and 4. One server addition here (section 3 below). `FakeBackend` learns the endpoints it lacks.

## 1. Workouts view

Chips: **4 weeks**, **12 weeks** (default), **1 year**. They mean the current week plus the 3, 11 or 51 before it. Fetch `stats?weeks=52` once and slice it. They change the two weekly charts only.

1. **Orange block** (the last full week, Monday to Sunday): "33,500 kg" / "lifted last week, up 5% on the week before" ("down 3%", "the same as the week before"; no comparison when the week before had nothing). Then "4 / workouts", "79 / sets", "4 h 10 min / training" (singular too). No workout last week: "No workouts last week", no figures.
2. **Card "Weekly totals"**, chips **Volume**, **Sets**, **Time**. One bar per week, the last full week orange with its value, the current week grey and labelled "This week". A dashed line "Average 29.5K" over the full weeks in the range, leaving out the current week and every week before the first workout ever (weeks without training after that are real zeros). Footnote per mode, e.g. "Volume is weight × reps, added up over every set, in kg."
3. **Card "Sets per muscle, last 7 days":** one row per muscle from `muscles`: plain name (the app's muscle names), bar, value, and a tick at the 4-week average with the legend "your usual week (4-week average)". No ticks and no legend when the average is null. Long names and 2x text must not overlap: stack if needed. Screen readers: "Quads, 14 sets, usually 13.5". No rows: "No sets in the last 7 days."
4. **Month grid:** month name (with the year when not this year), previous and next buttons (48 dp, tooltips). Weeks start on Monday. Trained days are filled orange, today is outlined. Next is disabled on the current month, previous on the month of `first_workout_date`. Tapping a trained day opens that workout (`/workout/:id`); two or more that day show a list first. Reuse the step 1 flow in the Workouts screen calendar (move it to `features/workouts/`, do not copy it). Footer: "Trained 12 days this month. Tap a day to see the workout." (past months: "Trained 12 days in November."). Days are at least 48 dp tall; each has a screen reader label saying the date and whether it was trained. Its own loading and error states.
5. **Card "Steps and cardio"**, chips **Steps**, **Cardio**, same week range. Steps: average steps a day per week (over days that have an entry), dashed goal line "Goal 10,000" from the profile's `step_goal` (no line without a goal), "Average steps a day. Last week: 8,700." Cardio: total minutes per week, "Cardio minutes. Last week: 90." A week with nothing logged is a gap. Data from `/api/cardio/steps` and `/api/cardio/sessions` with enough `days` for 52 whole weeks. Its own loading and error states. Nothing logged: "Log steps or cardio to see them here."
- **Empty state** (`first_workout_date` null): a card "Log a workout to see your volume" with a button to Workouts, instead of cards 1 to 4. The steps and cardio card still shows.

Add `step_goal` to the app's `Profile` model (nullable; parse only, editing is batch 5).

## 2. Lifts view

Chips: **4 weeks**, **12 weeks** (default), **1 year**, filtering one fetch of `/api/exercises/lifts`.

- Card "Heaviest weight, latest session", one row per exercise, server order: name; under it the change between the first and last session inside the range, with the time between those two ("up 10 kg in 10 weeks", "down 2.5 kg in 9 days", "same weight over 6 weeks", "1 session in these 12 weeks", "Not done in these 4 weeks"); a small line (no axes) of the sessions in range when there are two or more; the latest heaviest weight ("80 kg").
- Bodyweight exercises (`bodyweight` true) use `top_reps`: "12 reps", "up 3 reps in 6 weeks", and the card title stays. Mixed lists are fine.
- The whole row is one button (48 dp or more) that pushes `/lifts/:exerciseId` with the name, and has one screen reader sentence with name, value and change. Long names wrap; at large text the line moves under the name or is dropped before anything is cut off.
- **Empty state:** "Log a workout to see your lifts" with a button to Workouts.

## 3. Server: history for any month

`GET /api/workouts/history` gains an optional `month=YYYY-MM`: all sessions with `local_date` in that month (same row shape, paged); `days` is ignored then; a bad month is 400 like the calendar. The month grid uses it, so months older than a year still open. Tests included.

## Tests

Real screens through `FakeBackend`: every state above; chips; the average's exclusions; no comparison; grid navigation to an earlier month and across a year, opening a workout from an old month, the chooser for two sessions, double tap; lifts wording for each case, bodyweight, row tap into the detail and back keeping the chip and scroll; midnight and a Monday rollover with a fixed clock; two users; semantics; layout at 390 and 360 wide at 1.0, 1.3, 2.0.

## 4. Learned from the last two reviews

- A route pushed on top of Progress (`/workout/:id`, `/lifts/:exerciseId`, Workouts from an empty state) leaves these views alive. When it returns, reload what it may have changed.
- Before committing, break each of these yourself and make sure a test goes red: a value left out of a chart's scale, bars or dots placed by list position instead of date, a provider not reloaded after a change, one of two sources of a value winning over the other.
- Chart date labels are handled by the shared date row now. Do not give it a fixed height.
- Check text fit with a realistic font, not the Ahem test font (see how `metric_charts_test.dart` loads Roboto).
