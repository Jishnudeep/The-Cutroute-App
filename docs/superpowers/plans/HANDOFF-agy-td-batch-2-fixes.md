# Batch 2 review fixes

Commit message: `fix: Today review fixes for the header, midnight and Daily targets`. Write each test first and see it fail. Each new test goes through the real app and router.

## 1. Daily targets must return where it was opened from

Opened from Today (or Progress Food), "Not now" and "Start tracking" call `context.go('/workouts')`, so the user lands on Workouts. The screen also has no back button.

- When `/daily-targets` can pop, both "Not now" buttons and "Start tracking" pop back, and the app bar shows a back button.
- When it cannot pop (onboarding reaches it with `go`), behaviour stays as it is.
- Tests: from Today, each of the buttons and the back button returns to Today, and the new targets show on the card.

## 2. Today can show yesterday under "Today"

`selectedTodayDateProvider` outlives the screen and `TodayScreen` never syncs when it is created. Leave Today for another tab, pass midnight (or resume the app there), come back: the old day is still shown as "Today".

- Opening the Today tab always starts on the current day. Screens pushed on top of Today and popped keep the selected day.
- Tests with a fixed clock: (a) on Today, go to Nutrition, move the clock past midnight, tap the Today tab: new date, and the summary request uses it; (b) select a past day, open Profile and come back: still that day.

## 3. Header layout

The avatar sits about 70 px in from the right edge, because a `Flexible` title and a `Spacer` split the free space. Match `today.html`: arrows hug the title on the left, the avatar is at the right edge, and the title gets all the width that is left.

- Test at 360 wide, 1x and 2x: the avatar's right edge is within 16 px of the screen edge, and "Yesterday" at 2x is not scaled down below its 1x size.

## 4. Status card bars

With "includes 140 kcal from cardio", the calorie bar drops below the protein bar. Put that line **under** the calorie bar, so the two large bars stay level. Test that the two bars have the same top at 390 wide, 1x.

## Final message

The test counts you actually got (run the full `flutter test` once more at the end), the commit hash, and anything you noticed and did not fix.
