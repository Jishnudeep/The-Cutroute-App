# Batch 6: fixes from the review of batches 4 and 5

Read `HANDOFF-agy-today.md` first. Commit message: `fix: Today resume, steps day, + button room and past-day wrap`. Write each test first and see it fail.

## 1. Resume from the + sheet can say the routine was deleted

With a workout in progress and routines still loading or failed, tapping "Resume <name>" in the + sheet shows "This workout's routine was deleted. You can discard it." That is false and invites the user to discard a real workout.

`_resumeWorkout` may say that only when the routine list loaded and lacks the routine. Otherwise wait for the list (load it again if it failed), then resume. If it still cannot load, show that load error. Test both: routines slow, routines failing then working, routines failing.

## 2. Steps save to the day the sheet names

The steps sheet shows "Today's steps" for the day it was opened on, filled with that day's count. Saved after midnight, `followClock` writes that count to the new day. Save to the day the sheet shows, from Next and from the + sheet, and remove `followClock`. Change the test that expects the new day. The weight sheet stays as it is.

## 3. The + button never sits over a logged number

At 390 wide the button's left edge touches "48 g protein". Give the Logged rows a right inset so no row text or badge can be horizontally under the button, at any scroll position. Test at 360x800, 1x and 2x, with a long meal name: every logged row's text ends left of the button's left edge. Logged titles stay at least 220 px wide at 360 and 2x.

## 4. Past-day captions

"protein under your 180 g" wraps with "g" alone on the second line, and then the two bars sit at different heights.

- Join the number and its unit with a non-breaking space in every status card caption.
- When one caption takes two lines and the other one, the two bars still start at the same height (side-by-side layout only).

Test at 390 and 360 wide, past day, with a real Roboto.

## 5. Weak tests

The code is right in each case; each test passed with the rule deliberately broken. Commit these separately: `test: tighten the + sheet and cardio switch tests`.

- **Past weight:** from the + sheet on a past day, the weight saved carries that day's date.
- **Past meal:** from the + sheet on a past day, the meal form's date is that day, and the saved meal has it.
- **Past steps:** from the + sheet on a past day with a different count today, the field is filled with that day's count.
- **Two sheets:** calling the + button's action twice in one frame opens one sheet.
- **Cardio switch, Today:** push Profile from Today's avatar (Today stays mounted), turn the switch on, go back, and the budget includes cardio. Break the `todaySummaryProvider` reload to see it fail.
- **Cardio switch, Nutrition:** with Nutrition already loaded, turn the switch on and return to it: the budget includes cardio. Break the `nutritionDayControllerProvider` reload to see it fail. If a reload turns out to be unnecessary, say so instead of writing a test that cannot fail.

## Final message

The test counts you actually got (full `flutter test`), the commit hash, and anything you noticed and did not fix.
