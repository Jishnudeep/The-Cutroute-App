# Batch 2 review fixes (Nutrition tab)

Master rules apply. Each fix gets a test that fails first. Commit message: `fix: batch 2 review fixes`

1. **The day stays on yesterday after midnight.** If the person was looking at Today, then after midnight (screen open, app resumed, or coming back to the tab next morning, because the providers live on) the selected day is yesterday's date, so "Add meal" quietly logs to the wrong day. Make the selection "follow today" until the person picks another day: after midnight the screen shows the new today and loads it. A day the person picked on purpose stays. Picking today again means follow today again.
2. **The tab never reloads when you come back to it.** Entering the Nutrition tab refreshes the shown day, keeping the old content on screen while it loads (one load on first entry, not two).
3. **Leaving the form while saving breaks the refresh.** For an unchanged "Add again" form, back works during the save; the code after the `await` then uses `ref` on a disposed widget, so the day view never shows the saved meal. Take what you need from `ref` before the first `await` and refresh the day whether or not the form is still open. Also close the form as soon as the save itself succeeds: do not make people wait for the day's reload.
4. **After a failed save the meal may still exist** (the answer was lost). Leaving the form after any failed create refreshes that day.
5. **Save with a problem off screen looks like nothing happened.** When Save finds problems, move focus to the first field with one so it scrolls into view (360x640, keyboard open). For a missing meal type, scroll to it.
6. **The hint flashes while typing** ("4", "40", "400" each trigger it and the screen reader repeats it). Show or change it only after typing has paused for about 700 ms, or when the field is left; hide it at once when the numbers agree. No pending timer after the form closes.
7. A failed refresh shows a banner without a way to retry: give it Try again. (A failed delete needs none: the row is still there.)
8. The raw `Color(0xFF7FAA69)` in `kinetic_button.dart` becomes a named colour in `AppColors`.
9. Extra test: user A's slow day answer arrives after A signed out and B signed in; B never sees it.
