# Today and Progress: design brief

Date: 2026-12-21 · Status: Today layout and orange look accepted 2026-12-22; Progress and logging sketches awaiting the owner's yes · Source: impeccable critique (21/40) and shape round

Decisions the owner made:
- Today becomes the screen the app opens on.
- kcal left and protein left share the lead.
- Whether cardio calories count toward the budget is a setting, off by default.
- AI Reviews leaves the tab bar and Progress takes its place.
- Progress gets the full depth, including a new backend endpoint.
- The Today layout is **status, next, log**: `.impeccable/mocks/decision/today-v2.png` and `today-v2-log-sheet.png`. It replaces the timeline (2026-12-22), because there Start and Add moved further down with every item logged.
- The look is **orange** (`.impeccable/mocks/decision/look-a-marker.png`), chosen 2026-12-22.
- Workouts get volume and weight-lifted tracking with graphs, and the workout logging screen is redesigned (asked for 2026-12-22). Sketches: `.impeccable/mocks/progress/`.
- Everything the server already calculates or stores gets a place in the app (asked for 2026-12-22): a Food view in Progress, past workouts, steps and cardio trends, a step goal, the daily fiber total and older AI reviews.

## 1. Job and audience

An active lifter on a cut, one-handed, opens the app 3 to 6 times a day for a few seconds each time:
- after the morning weigh-in
- at meals
- before the gym
- in the evening

Operate mode: the screen must answer **"what's left today, and what's next?"** in one glance. Logging should be one tap away from that answer.

## 2. Outcome and proof

- **Success:** the owner stops visiting three tabs to check the day. Weigh-in, the next meal and the next workout each start from Today in 1 to 2 taps.
- **Proof** comes only from the user's own logs: the meal summary, weight log, workout sessions, cardio and steps. No new metrics, no score, no invented numbers.

## 3. Selected direction

**Today = what's left, what's next, what's logged, in that order.**
- **Status card:** kcal left and protein left at equal size, the largest type on the screen. Carbs and fat sit below them, smaller. Straight bars, not rings.
- **Next:** the open actions, always directly under the status card so they never move down the screen.
- **Logged today:** a compact list in time order, each item at its real logged time.
- **A + button** above the tab bar logs a meal, weight, workout, cardio or steps.
- **A week strip** under the title shows which days have food logged and opens those days.

**Progress = four views behind a Material segmented button: Weight, Food, Workouts, Lifts.**

**Look:** near-black warm background `#15130f`, cards `#26221c`, text `#f4efe6`, secondary text `#c9c0b2`, one accent `#ff9240` with `#1f1003` on it. Bricolage Grotesque for titles and large numbers, Inter for the rest. One solid orange block per screen holds the most important number or control. The colorize step turns these into theme tokens and should lighten the cards, which are only 1.17:1 against the background.

## 4. Scope and boundaries

- **In scope:**
  - **New screens:** Today, Progress, and a past-workout screen. **Redesigned:** workout logging and Recovery.
  - **Weight:** a log-weight sheet and a weight trend calculation.
  - **Navigation:** the tab bar becomes Today, Workouts, Nutrition, Cardio, Progress, and the app opens on `/today` after sign-in and onboarding.
  - **AI Reviews:** moves to a pushed screen.
  - **Profile:** an avatar in the Today header.
  - **The cardio budget setting.**
  - **Active workout logging:** the layout in section 5. Set logging, rest timer, finish and discard behavior stay as they are.
  - **Backend additions:** listed in section 8.
- **Untouched:**
  - Nutrition, Cardio and Workouts tab content, except the fiber line in Nutrition.
  - The meal form.
  - AI review content and limits.
  - Applying the orange look to the other tabs. That is the polish step after this one.
- **Anti-goals:**
  - invented times or a schedule
  - a daily score, streaks or gamification
  - red for "over budget" (over is information, not an error)
  - a second place to edit profile details
  - showing a projected date without enough data

## 5. States and ranges

### Today: status card
- **Normal:** "640 · kcal left of 2,100" and "62 g · protein left of 180 g", each with a bar. Below, "Carbs 151 of 210 g" and "Fat 43 of 60 g".
- **Over budget:** "120 kcal over", in a neutral or warning style, with the meter full.
- **No targets set:** the status card becomes "Set your daily targets", which opens Daily targets.
- **Cardio setting on:** the kcal figure adds "includes 140 kcal from cardio".

### Today: Logged today (in time order)

| Row | Time used | Content | Tap |
|---|---|---|---|
| Weigh-in | weight `created_at` | weight, 7-day average, weekly rate | weight sheet |
| Meal | `logged_at`, else `created_at` | name, kcal, protein, Estimate tag when AI-filled | meal edit |
| Workout | `start_time` | routine name, sets, duration, effort | past workout |
| Cardio | `created_at` (see below) | session details | Cardio tab |

- A cardio session logged for another day shows without a time.

### Today: Next (open actions, no times)
- The app has no schedule, so nothing here shows a time.
- **Weigh-in:** shown only until the user weighs in. Opens Log weight.
- **Workout:** a workout in progress shows "Resume", first in the open section. Otherwise the next routine shows "Start". With no routines it shows "Build a routine". After a workout is finished today, there is no workout slot.
- **Next meal:** **one** slot, typed by time of day with the existing meal-type rule, carrying the kcal and protein left. Opens the meal form with that type preset. Up to two recent meals sit under it as repeat chips; tapping one opens the form already filled in.
- **Steps:** "6,240 steps", "3,760 to your goal of 10,000", a bar and Add. With no goal set, only the count and Add. Past the goal it reads "Goal of 10,000 reached".
- **Review my day:** the last row. It's the most prominent action from 18:00, and opens the review flow, which keeps its Gemini notice.

### Today: everything else
- **First open of the day, nothing logged:** the Logged today section is hidden and Next leads with the weigh-in.
- **Loading:** skeleton tiles and rows.
- **Errors:** each section fails on its own, with ErrorBanner and Try again. If meals fail, the workout and weight still show.
- **Pull to refresh** is supported.
- **Midnight:** the day follows the device date.

### Today: week strip and past days
- Seven days ending today. A day with food logged has a check; a day without is an empty outline. No streak count and no warning color.
- Tapping a day, or the arrows beside the title, shows that day's status card and log. Next is hidden on past days, and + logs to the day on screen.

### Today: + sheet
- Rows: Meal, Weight, Workout, Cardio, Steps. Each says something useful, such as "Last: 82.4 kg this morning".

### Progress: Weight view
- **Chart:** daily weigh-ins as dots, a smoothed trend line that also tracks the slope (see section 8), and a dashed target line. The range can be 30 days, 90 days or all.
- **Change table:** weight trend change over 7, 14, 30 and 90 days, each shown only when there is enough data.
- **Stats:** the 7-day average, the weekly rate over 14 days, and on pace, behind or ahead against the plan.
- **Projection:** a date appears only with 3 or more weigh-ins spanning 10 or more days and heading toward the target. Otherwise it reads "2 more weigh-ins to project a date".
- **Actions and history:** a Log weight button and a history list. An empty state invites the first weigh-in.

### Progress: Food view
- **Range:** 4 weeks (daily bars), 12 weeks or 1 year (weekly averages).
- **Lead card:** average kcal a day over the last 7 full days and the difference from target, protein a day, days logged, and the weekly weight trend. Today is left out because it isn't finished.
- **Calories and Protein:** one bar chart each, with a dashed target line. The last 7 days are orange. Days over target look the same as other days.
- **A day with nothing logged is a gap, never a zero,** and is left out of averages.
- **Daily average table:** protein, carbs, fat and fiber. Fiber says how many meals had it filled in, because photo and text estimates don't include fiber and the total would otherwise read low.
- **No targets set:** no dashed lines, and the lead card offers "Set your daily targets".
- **Empty state:** "Log a meal to see your averages".

### Progress: Workouts view
- **Range:** 4 weeks, 12 weeks or 1 year.
- **Lead card:** kg lifted in the last full week, the change on the week before, and that week's workouts, sets and training time.
- **Weekly totals:** one bar chart that switches between Volume, Sets and Time. The last full week is orange, and a dashed line marks the average of full weeks. The current week is shown but left out of the average.
- **Sets per muscle, last 7 days:** ranked bars, each with a tick for the user's own 4-week average. No outside target is shown.
- **Month grid:** previous and next arrows; trained days are filled and today is outlined. Tapping a trained day opens that workout. Two sessions on one day show as a list first. Footer: "Trained N days this month".
- **Steps and cardio:** one weekly chart that switches between average steps a day, with the goal as a dashed line, and cardio minutes.
- **Empty state:** "Log a workout to see your volume".

### Past workout
- Routine, date and times; kg lifted, sets, minutes and effort; each exercise with every set and its volume, and "Best" where it set a record; and the private note, marked "Only you can see this. It is never sent to AI reviews."
- No effort or note saved: those parts are left out.

### Progress: Lifts view
- **List:** each logged exercise with its latest heaviest weight, the change over the range, and a small line.
- **Detail:** a lead card with best estimated one-rep max, heaviest weight, most volume and sessions; then **two separate charts**, heaviest weight (line) and volume (bars), never two scales on one chart; then recent sessions with every set. "Best" marks a session that beat all earlier ones on estimated one-rep max. The first session is not marked.
- **Bodyweight exercises** (0 kg logged) chart reps, because weight and volume would both be 0.
- **Empty state:** "Log a workout to see your lifts".

### Workout logging
- **Set table:** each set with last time's weight and reps beside today's. The current set is outlined, done sets are checked, and a set that beats the best estimated one-rep max says "Best".
- **Volume:** kg so far today against last time, over small bars for the last 8 sessions. Hidden when text is enlarged or the screen is short.
- **Graphs** opens that lift's detail and returns to the same set.
- **Orange panel at the bottom:** rest timer with -15 s, +15 s and Skip; weight and reps with large minus and plus buttons; and Log set N. The timer row is absent when no rest is running.
- **First time doing an exercise:** the Last time column reads "None" and the bars are hidden.

### Recovery (redesign asked for 2026-12-22, sketch: `.impeccable/mocks/progress/recovery.png`)
- **Lead card:** the advice first, "Train chest and shoulders" and "Let your quads, hamstrings and glutes rest", with a button that starts the next routine.
  - It names up to two ready muscles, longest since trained first, and never two from the same area (back, lats, traps and rear delts count as one area).
  - If the next routine trains a resting muscle, the card says so: "Push Day A trains chest, which is 47% recovered". Start still works.
  - Nothing ready: "Rest or go light today". No rated workouts yet: "Finish and rate a workout to see your recovery".
- **Body map:** front and back side by side, no Anatomy/Breakdown switch. Ready `#ff9240`, almost `#c26e30`, resting `#8a5229`, no estimate `#3d372e`, with a legend. Tapping a muscle outlines it and shows its percentage and ready day under the map. Same cut-offs as today: under 40, 40 to 80, over 80. The map must include Back and front Traps, which can't be tapped today.
- **Still recovering:** least recovered first, with percentage, bar, when it was trained, effort and the day it will be ready. Days, not hours, because it is a rough estimate.
- **Ready:** grouped by when they were last trained. **No estimate:** one collapsed row at the end.
- **How this is estimated:** plain text at the bottom, replacing the info button that does nothing. It says the number of sets isn't counted.
- **Screen readers:** the lists carry everything the map shows.
- **Today:** the workout slot adds "all muscles ready", or names the least recovered muscle, such as "Chest is 47% recovered".
- The Last trained tile is removed, because it showed the selected muscle's time as if it were the last workout.
- **Backend:** no change. `/api/workouts/recovery` and the routine's muscle groups already cover this.

### Smaller additions
- **Nutrition:** a fiber line under the day's macros, "Fiber 18 g, from 3 of 4 meals". Hidden when no meal has fiber.
- **Step goal:** edited in Profile under Daily targets.
- **AI Reviews:** reviews from the last 30 days, instead of 7.

### Log-weight sheet
- A NumberStepper in 0.1 kg steps, prefilled with the last weight, and Save.
- If today already has an entry, it reads "Replaces this morning's 82.6 kg".
- On save:
  - write to `/api/weight`
  - update `profile.weightKg`
  - refresh Today and Progress

## 6. Interaction and layout

- **Today header:** the title "Today" with day arrows, and a profile avatar on the right, which opens Profile.
- **Thumb zone:** the + button is always in reach of the thumb. Start and Add stay in the middle of the screen. The status card is read-only.
- **Touch targets:** at least 48dp; text at least 12sp.
- **Headings:** Next and Logged today are headings for screen readers. The + button never covers a number in the list, and the list scrolls clear of it.
- **Progress:** a segmented button under the app bar. Each view keeps its scroll position. Charts follow the fl_chart conventions already in use and have text equivalents for screen readers (latest value, trend and rate).
- **Sheets:** Material bottom sheets with Back to dismiss.
- **AI Reviews screen:**
  - reached from Today's "Review my day" and from a "Review my week" link on Progress Weight
  - keeps its existing list, its redo action and its 10-a-day limit
  - shows the remaining count up front ("7 of 10 left today")

## 7. Evidence behind the layout

Checked 2026-12-22 against eight apps (App Store screenshots and help pages, not hands-on use):
- All four food apps (MacroFactor, MyFitnessPal, Cronometer, Lose It) lead with calories and macros.
- A + button to log: MacroFactor, MyFitnessPal, Cronometer, Happy Scale.
- Moving between days: MyFitnessPal, Cronometer, Lose It, Fitbit.
- Effort, forgetting and guilt end food logging: https://pmc.ncbi.nlm.nih.gov/articles/PMC4755274/
- Bars read faster than rings or gauges: https://www.nngroup.com/articles/dashboards-preattentive/
- Complaints after MyFitnessPal's redesign (anecdotal) were about extra taps, hidden meals and hidden weight: https://community.myfitnesspal.com/en/discussion/10950273/new-interface-comments

Workout side, from help pages:
- Hevy charts sets per muscle group and compares volume, sets, time and workouts between periods: https://help.hevyapp.com/hc/en-us/articles/35702030346903-Hevy-Statistics-Explained-Track-Your-Training-Progress-and-Muscle-Growth
- MacroFactor's workout dashboard shows sets and volume over time and per muscle group: https://help.macrofactorapp.com/en/articles/275-getting-to-know-your-workouts-dashboard
- More weekly sets went with more muscle growth in a meta-analysis (abstract read only), which is why sets per muscle is shown beside kg: https://doi.org/10.1080/02640414.2016.1210197

## 8. Constraints and open decisions

**Backend:**
- `GET /api/workouts/{id}`: one session with its sets (exercise name, reps, weight) and feedback (effort, private note). This is the new endpoint.
- `GET /api/workouts/stats?weeks=N` (new): per week, volume in kg, sets, minutes and sessions; and sets per muscle for the last 7 days with the 4-week average. Completed sessions only. Reuse `session_volume`.
- `GET /api/meals/daily?days=N` (new): per logged day, kcal, protein, carbs, fat, fiber, meal count and count of meals with fiber. It also answers the week strip.
- `/api/meals/summary` needs the count of meals with fiber.
- Steps and cardio already return up to 90 days, which covers 12 weeks; 1 year needs a higher limit. AI reviews already return up to 30 days.
- `step_goal` is already on the profile (default 10,000). The app has to read and save it.
- Kg lifted and sets for the last 7 days are already worked out in `review_snapshot.py` for the weekly AI review. Share that calculation with the stats endpoint so the two never disagree.
- `GET /api/exercises/{id}/history` already returns heaviest weight, estimated one-rep max, volume and records per session. The app does not call it yet. It needs each session's sets for the recent list, and `is_pr` currently marks the first session.
- The Lifts list needs one call that returns recent heaviest weights for all exercises, instead of one request per exercise.
- Each exercise has one muscle group, so a set counts for one muscle only. There is no warm-up flag, so warm-up sets count too.
- `GET /api/weight/trend`: points, smoothed trend, 14-day rate, pace status and projected date. Implement it as a pure function with tests, per the October spec, Gap 2. A plain EWMA (weight 0.1) sits about 0.6 kg above the real weight on a steady 0.5 kg a week cut, so also smooth the slope.
- A profile field `cardio_adds_to_budget` (default false), applied in `/api/meals/summary`'s remaining-calories figure or returned beside it.
- Workout history rows need the routine name for Logged today and the past-workout screen.
- The week strip needs to know which of the last 7 days have meals logged. No existing endpoint answers this; `/api/meals/daily` will.

**App:**
- A route `/today` and a `/progress` shell route.
- `/reviews` becomes a pushed route.
- Remove the AI tab from the nav.
- Remove the `/welcome` route and the stock avatar URL while touching the router.

**Reuse:** KineticCard, ErrorBanner, NumberStepper, the existing meal-type-by-time rule, and the providers already used by Nutrition, Cardio and Workouts.

**Settled already:** metric only; dark theme only; the Gemini notices stay as they are.

**Open, for the builder to ask rather than invent:**
- the copy for the "Review my day" row
- whether a rest day suppresses the workout slot (the default is no: it always shows the next routine)
