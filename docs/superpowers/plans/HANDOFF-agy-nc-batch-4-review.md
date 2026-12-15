# Batch 4 review: fix these before the final pass

Read `HANDOFF-agy-nutrition-cardio.md` first. The director read the whole Cardio diff and the batch 3 fixes, ran the app as a web build at 390x844 against the real routers with in-memory data, and broke the code on purpose to see which tests notice. The flows work. Fix the points below, each with a test that fails before the fix. Commit message: `fix: batch 4 review fixes`

## Must fix

1. **"Last 7 days" hides today.** Seven 96 dp columns sit in a sideways scroller that starts at the oldest day, so a phone shows Tue, Wed and Thu and nothing says there is more. Remove the columns and the sideways scroller. Use one layout at every text size: seven rows, oldest to newest, today last and marked. At normal text one line per row: day ("Tue 8", "Today"), a horizontal bar scaled to the biggest day, "30 min", "8,420 steps". When the line does not fit, the numbers wrap under the day. Every row at least 48 dp. Test at 360x640 at 1.0, 1.3 and 2.0: all seven days are laid out inside the card's width, and there is no horizontal `Scrollable`.

2. **"None" and "0 min" are both shown for an empty day.** Only "None". Steps of 0 that were typed stay "0 steps".

3. **Unknown is shown as "nothing".** When steps failed to load and sessions did not, each day's screen-reader label says "steps not typed in" and a tap opens an empty steps sheet, where saving replaces a number the person never saw. When sessions failed it says "no cardio". Leave the part that is not loaded out of the label, and make the row not tappable while steps are not loaded.

4. **Totals for an empty week read like data.** "0 minutes in 0 sessions" becomes "No sessions in these 7 days."; "0 steps over 0 days" becomes "No steps typed in."

5. **Signing out: the test does not notice when the reset is removed.** Deleting the `cardioControllerProvider` line from `user_state_reset.dart` leaves every test green, because the reload on tab entry hides it. Add a test where user A has data, signs out, user B signs in, and B's requests are **held**: the Cardio tab shows none of A's steps or sessions while waiting, and none after B's load fails. Check that the Nutrition tab has the same test; if removing its line also stays green, add it there.

6. **Work after sign-out.** `refreshSessions`, `loadSteps`, `loadSessions`, `loadAll`, `deleteSession`, `saveSteps` and the Nutrition `refreshForDate`, `refresh`, `loadDay` start with `ref.read`/`state` without checking `ref.mounted`. A form saves, the session ends while the request runs, and the captured old controller is then used: that throws inside `unawaited`. Return early when not mounted. Test with the real controllers: capture, invalidate, call, no exception and no request.

7. **A dialog on top of a form that is saving.** Press Save, then "Change day" before the answer: the save's `pop()` closes the date picker and the form stays open on a saved session. Disable "Change day" while saving. Apply the same rule to both forms: while `_isSaving` is true nothing can open a dialog, sheet or picker over the form.

8. **The steps sheet can still be dragged away while saving.** `PopScope` does not stop a modal bottom sheet's drag-to-close, so a failed save would vanish without a word. Pass `enableDrag: false`. Test by dragging the sheet down during a held save.

9. **A session can be saved where the app never shows it.** The date picker goes back to 2020 but the list shows 30 days, so an older session disappears after saving and cannot be deleted. Set `firstDate` to the first day the list shows (today minus 29), from one shared constant.

10. **"8,420" is refused in the steps sheet**, although that is how a watch and our own hint write it. Accept correctly placed thousands commas for steps ("8,420", "100,000"; not "84,20" or "8,42"). `_handleSave` uses a bare `int.parse` outside the `try`: use the same parser as the validator.

11. **The estimate's progress, error and result can be off screen.** They are drawn above the meal type while "Estimate from this description" is in the middle of the form; with the keyboard open the person taps and sees nothing happen. Put everything about estimating together: under the description field, the description button and the two photo buttons, then the sentence about Google, then the progress, error or result card. When the card appears or changes and is not fully visible, scroll it into view. Test at 360x640 with a 300 dp keyboard inset: after tapping, the progress card, and after a 503 the error, are inside the visible area.

12. Copy: the meal form says "For Today". Write "For today" / "For yesterday", and keep weekday names capitalised.
