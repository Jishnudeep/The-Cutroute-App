# Batch 2: app leftovers (daily targets, safe repeats, number fields, honest deletes)

Read `HANDOFF-agy-fixes-and-reviews.md` first, then `HANDOFF-agy-fr-batch-1-backend.md` for the server contract (it is built). Commit message: `feat: daily targets after onboarding and from Profile, safe repeats and number fields`

## A. Daily targets

Someone who picked a goal sees "eaten" and never "left", because the app never asks the server to work out targets.

1. `Profile` gets `maintenanceCalories`, `dailyCalorieTarget`, `dailyProteinTargetG`, `dailyCarbsTargetG`, `dailyFatTargetG`, `floorApplied` (all optional), plus a pure helper that lists which of the six needed details are missing (gender, age, height, weight, activity level, goal). `ProfileRepository.calculatePlan()` calls `POST /api/profiles/me/calculate-plan`.
2. **Onboarding step 3, Finish.** Save as today. Then:
   - no goal chosen: go to Workouts, no plan call (as today);
   - goal chosen and nothing missing: call `calculatePlan`, then open the new "Your daily targets" screen;
   - goal chosen but something missing: open the same screen in its "missing details" form, no plan call.
   - the server refuses the plan (422): stay on step 3, show its message in the `ErrorBanner`, the person can change the target weight and tap Finish again;
   - the plan call fails for another reason: stay on step 3 with the usual message and Try again. The details are already saved; "Skip for now" still works.
   The plan call uses the profile that the save answered with, not what is on screen (steps 1 and 3 save different fields).
3. **"Your daily targets" screen** (`/daily-targets`, opened after onboarding):
   - calories per day, protein, carbs, fat, and "Calories to stay at your weight: 2,310" for maintenance;
   - "These are estimates, not medical advice.";
   - when `floorApplied`: "We kept this at 1,500 kcal, the lowest we suggest." with the number from the server;
   - button "Start tracking" to Workouts;
   - missing details form: "To work out your daily targets we also need your age and height." (only what is missing), buttons "Add details" (item 5) and "Not now" (Workouts).
   - opened without data (a deep link): load the profile itself, with loading and error states.
4. **Profile screen**: under the email, a "Daily targets" card showing the saved targets (same card widget as item 3), or "No daily targets yet. Set a goal to see how much is left each day.", or the missing details line. Button "Work out again" when a goal is set and nothing is missing; it calls `calculatePlan`, shows a spinner, and shows the result or an error in the card. Loading and failure of the profile itself: spinner, and `ErrorBanner` with Try again (today a failure shows nothing; Sign out stays visible and usable in every state).
5. **"Your details" screen** (`/profile/details`, from a "Change my details" button on Profile): gender, age, height, weight, goal (the four choices from onboarding plus "Just tracking, no goal"), target weight, activity level, filled with what is saved. Reuse the onboarding widgets, options and validators (move the option lists somewhere shared; do not copy them).
   - Save sends only the fields that changed. "Just tracking" sends `"goal": null` (the server then clears the targets). Clearing a field that had a value sends `null` for it.
   - After a save, if a goal is set and nothing is missing, call `calculatePlan`, then go back to Profile, which shows the new numbers. With a goal but something missing, go back and Profile says what is missing.
   - A refused plan (422) stays on the screen with the server's message. Any other plan failure: "Your details are saved, but we couldn't work out your daily targets. Try again." with Try again, which only repeats what is still needed.
   - Nothing changed: Save just goes back. Leaving with changes asks "Discard changes?" the way the routine editor does. Fields and buttons are locked while saving, no double submit, focus moves to the first invalid field.
6. Onboarding step 2 "Tracking only" also sends `"goal": null`, so someone who runs onboarding again and picks it goes back to "eaten".
7. Home, Profile and Nutrition show the new values without a restart: invalidate `profileProvider`, and make sure the Nutrition day reloads its summary.

## B. Safe repeats

8. `ActiveWorkoutController` makes a new `client_id` for every start attempt, so "Try again" after a lost answer can open a second workout. Keep the id of a start that has not been confirmed, use it again for the same routine, and drop it when the start succeeds, the workout is discarded, or another routine is started.
9. `logSet` keeps `_pendingSetClientId` after a failure, which is right: the server now takes the newest numbers for that id. Check that the state after the answer shows what the server stored (use the returned row), and that the pending id does not survive into another workout (start, resume, discard, finish and sign-out clear it).

## C. Number fields

10. Profile and onboarding fields already go through `parseDecimal`, which refuses NaN and infinity: add tests that type `NaN`, `Infinity`, `-Infinity`, `1e999` into height, weight and target weight and see the plain message and no request.
11. `NumberStepper`'s edit dialog uses `num.tryParse`: typing `NaN` during a workout sets the weight to NaN, `62,5` is silently ignored, and any other unreadable text closes the dialog as if it had been saved. Use `parseDecimal` (or `parseWholeNumber` for whole-number steppers), keep the dialog open with a plain message when the text cannot be used or is outside the limits ("Enter a number between 0 and 1000."), and dispose the text controller. `setWeight` in the controller ignores values that are not finite.

## D. Deletes

12. Deleting a routine that is already gone (404): close the sheet, refresh the list, and say "That routine was already deleted." in a snackbar. Other failures stay as they are. The app has no screen that deletes an exercise; do not add one.

Teach `FakeBackend` the profile endpoints it needs (`GET`/`PUT /api/profiles/me` with stored fields, `calculate-plan` with success, 400, 422, 500, held open) and the 404.

Tests: flow tests for every bullet in A through the real screens, including goal path to Nutrition showing "left", tracking only still showing "eaten", and two users (sign out while `calculatePlan` is held). Layout at 360x640 and 1.0, 1.3, 2.0 for the two new screens and Profile. Semantics and contrast for new text.
