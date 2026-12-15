# Batch 1: "Start workout" must actually start a workout (review finding B1)

Read `HANDOFF-agy-ux-fixes.md` first. Commit message: `fix: make Start workout and Resume workout actually start the workout`

## The problem

On the Workouts tab, tapping a routine opens a preview sheet with a "Start workout" button. It closes the sheet and pushes `/active-workout`, a screen that shows a spinner forever: nothing ever calls `ActiveWorkoutController.start(routine)`, and the controller's `build()` returns a future that never completes. The "Resume workout" card has the same bug (it only pushes `/active-workout`). No request is ever sent. The loading screen has no close button, so the user is stuck until system back. The existing tests call `start()` directly, which is why they never caught it.

Code: `cutroute-ui/lib/screens/workouts_routines_screen.dart` (the Start button around line 90, the resume card from around line 380, `activeWorkoutSessionProvider` at line 17), `cutroute-ui/lib/features/workouts/active_workout_controller.dart` (`build()` line 132, `start()` line 160), `cutroute-ui/lib/screens/active_workout_screen.dart` (loading and error branches around line 219), `cutroute-ui/lib/features/workouts/workout_repository.dart` (`active()`, `start()`, `previous()`), `cutroute-ui/lib/core/router/app_router.dart`.

## Acceptance

### A. Start works, tested through the real button
1. Widget test (new, in `test/screens/workouts_routines_screen_test.dart` or a new `test/flows/start_workout_flow_test.dart`): pump the real Workouts screen (with a fake `WorkoutRepository` and `RoutineRepository` via provider overrides and the real router, or the real screen inside a `GoRouter` with the `/active-workout` route), tap a routine, tap the real "Start workout" button, and assert that (a) `WorkoutRepository.start(routineId: ...)` was called with that routine's id, and (b) the active workout screen shows the first exercise name and a "Log set" button (not a spinner). This test must fail on the old code.
2. Same for "Resume workout": the fake repository returns an active session (with `routineId` and some logged sets) from `active()`. Tapping the Resume card must open the workout screen at the right exercise and set, with the logged sets counted, without calling `repo.start`. For this the app needs the routine: look it up in the routine list by `session.routineId` (the list is already loaded on this screen). If the session has no `routineId` or the routine no longer exists, show a plain message on the card ("This workout's routine was deleted. You can discard it.") and keep the Discard action. Test both the success and the missing-routine case.
3. The routine id is what is sent; do not send anything else. Do not change the wire contract.

### B. The workout screen can never be a dead end
4. The loading view gets a visible close button (48 dp, tooltip "Close") that leaves the screen (use `context.pop()` if it can pop, otherwise `context.go('/workouts')`).
5. The error view shows a plain-language message (not `$err`; for now: "Couldn't start your workout. Check your connection and try again.") and two buttons, "Try again" (re-runs the same start/resume, 48 dp) and "Back to workouts". Error text must be readable: use `AppColors.error` or `onSurface`, wrap in `Semantics(liveRegion: true)`.
6. If the controller is never given something to start (someone opens `/active-workout` directly, for example via a deep link or after the process was killed), the screen must not spin forever: with no start request it should send the user back to `/workouts` (redirect or immediate pop). Test this: pump the screen with a controller that has not been started and assert it ends up on Workouts. Implement it so that `build()` no longer returns a never-completing future (for example, an idle state that the screen treats as "nothing to show, go back").
7. Keep a way to retry: the controller must remember the routine it was started with, so "Try again" re-runs `start(routine)`.

### C. Starting over an unfinished workout (finding B1 "Related")
8. `start()` currently reuses any open session, even one from a different routine, and silently logs sets into it. Change it: if `repo.active()` returns a session whose `routineId` differs from the routine being started, do not reuse it. Instead surface a decision to the UI: a dialog "You have an unfinished workout. Resume it, or discard it and start <routine name>?" with buttons "Resume", "Discard and start new", "Cancel" (each 48 dp). "Resume" opens the existing one (as in A2), "Discard and start new" calls `repo.discard(session.id)` then starts the new one, and "Cancel" stays on the Workouts tab. If the open session is the same routine, reuse it silently as today. Test all four outcomes (same routine, different routine with each of the three choices) through the UI.
9. `start()` fetches `previous()` per exercise one after another, and one failure aborts the whole start. Fetch them in parallel (`Future.wait`), and treat a failure of one exercise's history as "no previous logs" for that exercise (do not fail the start). Test: one `previous()` call throws, the workout still starts and that exercise shows "No previous logs"; and the repository calls that matter (`active`, `start`) still happen once.
10. Double-tap protection: tapping "Start workout" twice quickly must send one start request (disable the button while starting). Test with two taps.

### D. Existing tests
11. Existing active-workout tests that call `start()` directly may stay, but add at least the new through-the-button tests above. Do not weaken or delete existing assertions.

## Out of scope for this batch
Everything else in the review. In particular the discard confirmations (H7), error colours and shared banner (H1), timeouts and the friendly-message map (H4): use a simple fixed message here; batch 3 replaces it with the shared one.

## Done when
`flutter analyze` 0 issues, `flutter test` green with the new tests, one commit with the message above, progress row added.
