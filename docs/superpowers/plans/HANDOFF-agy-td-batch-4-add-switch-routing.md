# Batch 4: the + button, the cardio switch and routing

Read `HANDOFF-agy-today.md` first. Two commits:

1. `feat: + button and log sheet on Today`
2. `feat: open on Today, cardio switch in Profile, remove the dashboard`

Write each test first and see it fail.

## A. The + button

- Sketches: `.impeccable/mocks/progress/today.png` (button) and `.impeccable/mocks/decision/today-v2-log-sheet.png` (sheet layout, in the orange look, not the sketch's blue).
- A 56 dp cream button with a dark +, bottom right above the tab bar. Screen reader label "Log".
- It never leaves a number unreachable: the list gets enough bottom padding to scroll the last row fully above the button. Test at 360x800, 1x and 2x: scrolled to the end, no text overlaps the button.
- Sheet title "Log" on today. On a past day the title names the day, for example "Log for yesterday" or "Log for Sat 19 Dec".
- The sheet scrolls when it does not fit (360 wide, 2x). Rows are at least 48 dp.

| Row | Second line (today) | Opens |
|---|---|---|
| Meal | "Type it, take a photo, or repeat a recent one". If the add form cannot repeat a recent meal, say only what it can do. | the meal form, add mode, date = day on screen |
| Weight | "Last: 82.4 kg today" / "yesterday" / the date, using the wording Next already uses; "No weigh-in yet" | the weight sheet (today: no date; past day: that day) |
| Workout | "Next: Push Day A", the same routine Next shows; "Resume Push Day A" when one is in progress; "Build a routine" with no routines | the same action as Next's button |
| Cardio | "Walk, run, cycle, swim" | the cardio session form with that day preset |
| Steps | "6,240 so far today"; "Not logged yet"; on a past day "6,240 that day" | the steps sheet for that day |

- Workout is left out on a past day.
- A second line that depends on data that failed or is still loading shows no number: "Weight" keeps working with "Log a weigh-in".
- Steps for a past day must show and save that day's steps, not today's. `/api/cardio/steps` returns a range; if the current providers only hold today, fetch the past day's value before prefilling, so saving does not silently replace it with a blank.
- The cardio form takes an optional initial date (go_router `extra`). Without it it behaves as now. The date must still count as "unchanged" for the discard check.
- Double taps on +, or on a row, open one thing.
- After saving from the sheet, Today, the matching tab and Progress show the new value. Reuse the reload paths Next and Logged today already use.
- Midnight: a sheet opened before midnight and saved after it follows the same rule as the weight sheet for today (no fixed date), for Weight and Steps.

## B. Cardio calories switch

- Profile, inside "Daily targets", under the step goal: a switch "Add cardio calories to budget", second line "Calories you log in cardio raise that day's calorie budget". Off by default. 48 dp, readable by screen readers as one switch.
- Saving: `PUT` the profile with `cardio_adds_to_budget`. While saving, the switch is disabled. On failure it goes back and shows the server's message (the server answers 503 when the database column is missing).
- After saving, Today and Nutrition show the new budget without a restart. Test both directions in a flow test.

## C. Routing and removing the dashboard

- The app opens on `/today` after sign-in, on app start when signed in, and after onboarding (finish or skip). Change `computeRedirect`, `sign_in_screen.dart`, `app_purpose_screen.dart`, `goal_details_screen.dart`, `onboarding_widgets.dart`, and the fallback in `daily_targets_screen.dart`. Read each other `go('/workouts')` and leave the ones that really mean "back to Workouts".
- `/dashboard` redirects to `/today`.
- Before deleting `dashboard_screen.dart`, list everything it shows or links to and where each item now lives. It has: current weight, target weight, "Add details" (goes to onboarding), trained N days this month, "Go to Workouts", a profile error banner. If one has no home, keep the dashboard file unused and say so in your final message.
- Android back on a tab: keep the current behaviour, with Today as the home tab wherever Workouts was the home tab (see `kinetic_bottom_nav.dart` and `back_navigation_flow_test.dart`).
- Delete `/welcome` if nothing navigates to it. `WelcomeScreen` itself stays, because `/` uses it.
- The stock avatar URL in `workouts_routines_screen.dart`: replace it with the same initial-letter avatar Today's header uses, opening Profile as it does now.

## D. Tighten three batch 3 tests

Commit: `test: tighten three Today tests`. The code is right; each test passed with its rule deliberately broken.

- **Chip meal type:** tapping a chip in the Dinner row for a meal saved as lunch opens the form with Dinner selected. Check the form's selected type, not only that it opened.
- **Time column:** with 12-hour times, also check that every time is drawn in full (its box is at least as wide as the text), not only that the icons line up.
- **Cardio retry:** tap "Try again" after the cardio request stops failing and expect the cardio row.

## Final message

The test counts you actually got (full `flutter test`), both commit hashes, the dashboard list with each item's new home, and anything you noticed and did not fix.
