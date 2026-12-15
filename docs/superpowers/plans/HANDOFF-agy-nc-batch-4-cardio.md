# Batch 4: the Cardio tab (sessions, steps, last 7 days)

Read `HANDOFF-agy-nutrition-cardio.md` first, the batch 1 cardio router and schemas, and the batch 2 Nutrition code: follow its structure (repository, day handling, form, error handling) and share what is the same instead of copying it. Commit message: `feat: Cardio tab with sessions, daily steps and a 7-day view`

No backend changes. If the contract does not fit, STOP and say so.

## Pieces

- `lib/features/cardio/`: models (`CardioSession`, `CardioType`, `CardioIntensity`, `CardioLimits`, `StepDay`), repository, validation, the week summary as a pure function, providers.
- `lib/screens/cardio_tracking_screen.dart`: replace the sample screen completely. A session form screen opened with `push`.
- `/cardio` opens the new screen. Remove the old cardio and steps models and `MockData.recentCardio` from `lib/core/models/models.dart` once unused; leave what AI Reviews uses. Update `test/screens/coming_soon_screen_test.dart`: only AI Reviews is left there.

## The tab

1. App bar title "Cardio". Coral accent. One "Log a session" button that does not cover the last row or the bottom bar.
2. **Steps today**: the typed number for today, or "No steps typed in for today." with an "Add steps" button ("Change" when there is a number). It opens a small sheet with one whole-number field (0 to 100,000), the day it is for, and Save. Say "Type the number from your phone or watch. CutRoute doesn't read it for you." Saving again replaces that day's number. Failure keeps the sheet open with what was typed.
3. **Last 7 days** (today and the six days before it), oldest to newest: for each day the minutes of cardio and the steps, with a simple bar for minutes scaled to the biggest day of the week. A day with nothing logged shows "None", not a zero bar that looks like data; steps not typed are "Not typed in", which is different from 0. Under it, totals: "90 minutes in 3 sessions", and steps as a total with the number of days typed in ("24,310 steps over 4 days"); no averages or goals. Tapping a day's steps opens the steps sheet for that day. It must be readable by a screen reader ("Tuesday 8 December: 30 minutes, 8,420 steps"), and at 200 percent text on 360 px it becomes a readable list instead of squeezing seven columns.
4. Calories: if any session this week has calories, one line "Calories burned: 420 kcal (from the 2 sessions where you entered them). This doesn't change your food allowance." None entered: no line. Never estimate calories.
5. **Recent sessions**: last 30 days, newest first: "Running, 30 min", the day, intensity in words ("Low", "Moderate", "High"), and distance and calories only when entered. Delete on each row (48 dp, tooltip) with `confirmDestructive`; a failure keeps the row and shows the error; a 404 means it is already gone: refresh quietly. Old rows with a null type or intensity show "Other" and no intensity.
   None: "No sessions in the last 30 days. Log your first one."
6. Steps and sessions fail separately: one error banner per part, each with Try again, and the other part still works. Pull to refresh. "Today" moves at midnight as in batch 2.

   The server counts "last N days" from the profile's timezone, which can differ from the phone's by a day: ask for one day more than you show (8 and 31) and cut the window in the app by the phone's calendar day.

## The session form

7. Activity (Walking, Running, Cycling, Swimming, Other) and intensity (Low "You can chat easily", Moderate "You can talk in short sentences", High "You can only say a few words") as choice tiles; nothing preselected for activity, "Moderate" is not assumed for intensity either: both must be chosen and an unchosen one gets a plain message on Save. Minutes (whole number 1 to 600). Optional: distance (0 to 500 km, comma or dot, two decimals at most), calories (whole number 0 to 5,000). Day: today by default, "Change day" opens a date picker, no future days.
8. Same behaviour as the meal form: messages under fields, one request on double tap, spinner, `ErrorBanner` with Try again, typed values kept, discard question, one UUID per form sent as `id`. The lost-answer trap exists here too and there is no update endpoint for cardio: if the server answers with a row that differs from what was sent, delete that row and create the session again with a new id. Test it, including the delete failing (show the error, keep the form). The database keeps two decimals for distance: round before sending and comparing, and make `FakeBackend` round too, or a "5.123" would loop.
9. Optional fields left empty are sent as null, never 0.

## Sign-out

10. New user-scoped providers are reset in `user_state_reset.dart`; two-user test.

## Tests

`FakeBackend` learns the cardio and steps endpoints with real behaviour. `test/flows/cardio_flow_test.dart`, `test/features/cardio/` (week summary: empty, gaps, 0 steps against not typed, across a month end and a daylight-saving change, a session older than 7 days but within 30 left out of the week), `test/layout/cardio_layout_test.dart` at 1.0, 1.3, 2.0, semantics in `test/a11y/semantics_test.dart`.

## Out of scope

Reading the phone's step counter, editing a session, the Home tab.
