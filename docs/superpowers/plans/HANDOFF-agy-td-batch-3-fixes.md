# Batch 3 review fixes

Commit message: `fix: Today review fixes for Next and Logged today`. Write each test first and see it fail.

## 1. Today and Recovery can name different next routines

Today picks the next routine from `history(days: 31)`; Recovery uses 365 days. With the last workout 40 days ago, Today offers the first routine and Recovery offers the next one. Use the same history for the next-routine choice on both. Test: last completed workout 40 days ago, Today shows the routine after it.

## 2. A past weigh-in can overwrite the current weight

`shouldUpdateProfileWeight` says yes when the latest weigh-in and the trend failed to load. Decide after saving: fetch the latest weigh-in again and update `profile.weight_kg` only if it is not newer than the saved day. If that fetch fails, update for today and do not update for a past day. Tests: past day with the latest request failing (no profile update), today with it failing (update).

## 3. Weigh-in opened for today

Opened from Today for the current day (the Next "Log" button, or today's row), call the sheet **without** a date, so a save after midnight goes to the new day as it does from Progress. Past days keep passing the date.

## 4. Logged rows do not line up

With 12-hour times, "12:40 PM" is wider than "8:05 AM" and pushes its icon and title right. Give every row the same time column, wide enough for the longest time at the current text size; rows without a time keep the same indent. Test with 12-hour times at 1x: all row icons share one left edge.

## 5. Large text is squeezed

At 360 wide and 2x, the buttons squeeze Next's text into a narrow column, and the time and icon take half of each logged row. From a text scale of 1.6 up:

- Next rows put the button **under** the text, so the text has the full width.
- Logged rows put the time on its own line above the title, with the icon at the left.

Test at 360 wide, 2x, with a real Roboto: "Review my day" is one line, and a logged row's title is at least 220 px wide.

## 6. Double taps

A second tap on Resume, on the weigh-in "Log", or on the steps "Add" before the next frame must not open a second screen or sheet. `_resumeWorkout` clears its guard straight after pushing; keep it until the pushed screen is left. Test by calling the button's `onPressed` twice in one frame.

## 7. Loading

While Next's weigh-in, workout or steps data is first loading, show a skeleton row in its place instead of nothing.

## Final message

The test counts you actually got (full `flutter test`), the commit hash, and anything you noticed and did not fix.
