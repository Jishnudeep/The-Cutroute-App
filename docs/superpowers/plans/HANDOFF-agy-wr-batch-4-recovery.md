# Batch 4: the Recovery screen

Read `HANDOFF-agy-workouts-redesign.md` first, then the brief's section "Recovery". Look at `recovery.png` and read `recovery.html`. Commit message: `feat: redesigned recovery screen`

Rewrite `lib/screens/muscle_recovery_screen.dart` (move logic into `lib/features/recovery/`; the body map may live in its own file). No server change. It uses `GET /api/workouts/recovery`, the routines, the active workout and workout history (all exist).

## Rules of the estimate

- A muscle has an estimate only when `last_trained_at` is set. The server answers 100% for a muscle never trained: that must never be shown or counted as ready.
- Resting: under 40. Almost: 40 to 80. Ready: over 80. One place in the code.
- "Ready" day: the moment it passes 80%, that is `last_trained_at` + 0.8 × `effective_recovery_hours`, in local time: "Ready tonight" (today, 17:00 or later), "Ready today", "Ready tomorrow", "Ready Friday" (within 6 days), else "Ready Friday 1 January". Days, never hours. A moment already past but still at 80% or less reads "Ready today".
- "Trained today", "Trained yesterday", "Trained 3 days ago", by local calendar day.

## Screen, top to bottom (title "Recovery", back arrow, no info button)

1. **Orange lead card.**
   - Title: "Train chest and shoulders": up to two ready muscles, the longest since trained first (ties: the order of `MuscleGroup`), never two from the same area. Back, lats, traps and rear delts are one area. Every other muscle is its own area. One muscle: "Train chest".
   - Line: "Let your quads, hamstrings and glutes rest." naming the resting ones (under 40), least recovered first; more than three: name three "and 2 more muscles". Omit when none.
   - No muscle ready but some estimated: "Rest or go light today". No muscle estimated: "Finish and rate a workout to see your recovery", no rest line.
   - If the next routine trains an estimated muscle that is not ready, add a line: "Push Day A trains chest, which is 47% recovered." (the least recovered such muscle).
   - Button: "Start Push Day A". **Next routine** = the routine after the one used in the most recent completed workout (history, `days=365`), in the order `/api/routines` returns, wrapping round; the first routine when there is no such workout or its routine is gone. Only routines with at least one exercise. No routines: "Build a routine" (opens the new routine editor). A workout already in progress: "Resume workout". While routines, history or the active workout are loading, show the button busy; if they fail, the card still shows its advice and offers "Try again" in the button's place. Recovery advice never waits on them.
   - Starting and resuming behave exactly as from the Workouts tab, including the unfinished-workout dialog, the start error and retry, and a double tap starting once. Share that code with `workouts_routines_screen.dart`; do not copy it.
2. **Body map card.** Legend "Ready, Almost, Resting, No estimate" (wraps at large text). Front and back side by side, labelled. Port the body from the SVG in `recovery.html` (same paths, one half mirrored); that sketch has proper shapes, the old ones are dropped. All 16 muscles are drawn, and Back and the front of Traps are included and tappable. Colour by tier. Tapping a muscle outlines it (cream) and shows under the map "Quads, 24% recovered" and "Ready Friday. Tap any muscle to see it here." For a ready one "Ready now."; with no estimate "Quads, no estimate yet". Selected at first: the least recovered estimated muscle, else nothing selected and the line "Tap any muscle to see it here." Keep the screen reader regions on the map. A tap picks the muscle under the finger, with some slack for small ones.
3. **Still recovering** (estimated, 80 or less), least recovered first: name, percentage, straight bar in its tier colour, "Trained yesterday, effort 8 of 10" (no effort part when null), "Ready Friday". Absent when empty.
4. **Ready**, grouped by the day last trained, longest ago first: "Chest, shoulders, triceps" / "Trained 7 days ago". Absent when empty.
5. **No estimate:** one collapsed row "5 muscles without an estimate" / "Finish and rate a workout that trains them" that expands to the names (screen readers hear expanded or collapsed). Absent when empty.
6. **How this is estimated:** "Each muscle has a set rest time of 1 to 3 days. Rating a workout harder makes it longer. The number of sets isn't counted, so treat this as a rough guide."

The old headline, the summary tiles (including "Last trained"), the Anatomy/Breakdown switch, the focus card and the Fraunces italic go. Loading and error states keep the back arrow. Pull to refresh.

## Tests

Logic unit tests for every rule above (area rule, ties, boundaries 39.9/40/80/80.1, ready day wording, next routine rotation, routine conflicts, none ready, none estimated). Through the real screen: tap map muscles including Back and front Traps; expand the no-estimate row; Start, Resume, Build a routine, conflict and failure; error then retry; sign-out. Keep the honesty checks from `test/screens/honest_recovery_test.dart` (rewrite them for the new screen, never weaken them). Layout at 360x640 and 390x844 at 1.0/1.3/2.0; touch targets; headings and labels; contrast.
