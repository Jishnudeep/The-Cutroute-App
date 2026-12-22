# Batch 2 review: fix these before batch 3

Read `HANDOFF-agy-workouts-redesign.md` first. The director read the batch 2 diff and ran the checks (backend 511 passed, analyze clean, flutter test 837 passed). Commit message: `fix: batch 2 review fixes`

1. **The calendar's weekday letter is 10 sp.** The minimum is 12 sp and these chips are now buttons. In `calendar_strip.dart` make it 12, and check the chip still holds its three lines: add a layout test of the Workouts tab's calendar with trained days at 360x640 and 390x844, text scale 1.0, 1.3 and 2.0, with no overflow and every trained day at least 48x48.
2. **A test that cannot fail.** `lifts_and_past_workout_layout_test.dart` expects `flagsCollection.isSelected` to be `isNotNull`, which is always true. Assert that "12 weeks" is selected and "4 weeks" is not, and that tapping "4 weeks" swaps them.
3. **No touch target checks on the new screens.** In the same file, use `expectMinTapTarget` for the three range chips and the back button of both screens, at every size and scale in the loop.

The director then broke 11 rules by hand. Seven were caught. These four were not, so no test guards them. For each, write a test, confirm it fails with the line removed, then restore the line:

4. **Sign-out reset of `liftHistoryProvider` and `workoutDetailProvider`** (`user_state_reset.dart`). The current sign-out test passes without either line, because the screen is disposed first. Test at container level: keep a listener on each provider (as a mounted screen would), sign out and in as another person, and check the new person's data is fetched and the first person's is gone.
5. **The calendar's double-tap guard** (`if (_loadingDay != null) return;`). The test pumps between the taps, so the disabled chip hides the guard. Tap twice with no pump between them.
6. **Calendar refresh after finishing** (`ref.invalidate(workoutCalendarProvider)` in `active_workout_screen.dart`). Through the real screens: start a workout from the Workouts tab, log a set, finish, leave the rating screen, and check today is marked. If that passes without the line, the line does nothing: delete it instead.
