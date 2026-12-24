# Batch 4 review fixes

Commit message: `fix: screen reader taps, Workout row in the + sheet`. Write each test first and see it fail.

## 1. Buttons with no tap action for screen readers

`Semantics(button: true, label: …, excludeSemantics: true, child: InkWell(onTap: …))` drops the child's tap action: the node has a label and no `SemanticsAction.tap`. Pass `onTap` to the `Semantics` itself. Affected:

- `today_screen.dart`: the + button, the + sheet rows, the repeat-meal chips, "Review my day", the Logged rows, the header avatar, the week strip days
- `workouts_routines_screen.dart`: the header avatar
- `features/workouts/calendar_strip.dart`: check whether its wrapped days are tappable, and fix if so

Test: on Today (with data, evening and midday), on the open + sheet and on Workouts, every enabled node flagged as a button has the tap action. Also invoke the action on the + button through semantics and expect the sheet. Disabled controls (the next-day arrow on today) keep no action.

## 2. The + sheet loses its Workout row

On today the sheet must always list Workout. Now it disappears after a finished workout (because Next hides its slot then) and while routines or history are loading or have failed.

- A workout already finished today: "Next: <the routine after it>", starting that routine.
- A workout in progress: "Resume <name>", even when routines or history failed.
- Loading or failed, nothing in progress: second line "Start a workout"; tapping opens Workouts.
- No routines: "Build a routine", as now.

Next on the Today screen does not change. One test per case.

## 3. One avatar

The Workouts header repeats Today's initial-letter avatar. Use one shared widget for both, and delete `core/widgets/kinetic_profile_avatar.dart`, which nothing uses now.

## 4. Notes

Add a row for batch 4, this fix and batch 5 to `docs/superpowers/notes/progress.md` under "Today, step 3".

## Final message

The test counts you actually got (full `flutter test`), the commit hash, and anything you noticed and did not fix.
