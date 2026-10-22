# Flutter UI Code Review

The flutter-ui-reviewer completed a full review of the frontend application. Here is a summary of the findings:

## Critical Issues

1. **active_workout_screen.dart:16** — `_completedSets` is hardcoded to size 4. This will crash with a `RangeError` for any exercise that has more than 4 sets. Must move initialization to `initState` or reinitialize dynamically.
2. **workout_feedback_screen.dart:46** — `_notesController` is never disposed, causing a memory and listener leak every time the user completes a workout and navigates away.
3. **app_router.dart:56–57** — Unsafe `state.extra` casting with stale debug fallbacks (hardcoded duration 48, volume 7420).
4. **workout_feedback_screen.dart:184** — `context.go` is called directly without a `mounted` guard, which is fragile when asynchronous operations (such as saving to database) are added.

## Important Improvements

- **Navigation Idiom Consistency**: Mixed navigation patterns: using `Navigator.pop` in a GoRouter app (`active_workout_screen.dart:30`); back buttons in new screens use `context.go('/workouts')` instead of `context.pop()`.
- **Duplicate Map Keys**: Duplicate map keys (underscore and space variants) in `muscle_recovery_screen.dart:20–60` (e.g. `'rear delts'` vs `'rear_delts'`).
- **Color Logic Duplication**: `_getPctColor` logic is duplicated between the state class and `SilhouettePainter` — should be extracted to a shared utility.
- **RPE Domain Logic Mixin**: `_saveFeedback` mixes RPE-to-fatigue multiplier calculations directly inside the widget instead of delegation.
- **Mock Data Mutation**: `MockData.muscleRecoveryStates` is mutated directly in the UI, which is an anti-pattern.
- **Static placeholders**: Hardcoded profile/avatar `NetworkImage` URLs with no visual fallback, hardcoded calendar strip date range, and a static rest timer.

## Polish & Accessibility (A11y)

- **Silhouette Scaling**: Silhouette hit-test scaling assumes a fixed 140×356 render size instead of deriving it dynamically from constraints/size.
- **Accessibility Semantics**: Missing `Semantics` tags on custom gesture detectors (ladder selector, rest adjustment buttons) and the custom silhouette tap zones, preventing screen reader users from accessing them.
- **Touch Target Sizes**: Calendar day cells are sized at 36×36, which is below the Material-recommended 48×48dp minimum touch target.
- **Enum Definitions**: Models use raw `String` fields instead of Dart `enum`s with proper serialization.
- **Rest Timer Action Buttons**: `-15s` and `+15s` buttons look interactive but lack gesture handlers.

---

# Pass 2 — Follow-up Review (Post-fix Verification)
*Reviewed against developer fix summary, 2026-05-24*

## Summary

The developer applied all seven planned fixes and the code compiles clean (`flutter analyze`: no issues). The critical crash (`_completedSets` size 4), the memory leak (`_notesController`), and the router casting bug are all genuinely resolved. The enum migration is thorough and idiomatically correct. However, three gaps remain — one a meaningful functional bug — alongside several new issues introduced by the changes. The codebase is not yet production-ready but is substantially safer and more maintainable than before.

---

## VERIFIED CLEAN — Fixes that are correctly implemented

**1. Enum migration (models.dart)**
All seven enums (`GoalType`, `Goal`, `ActivityLevel`, `MealType`, `ActivityType`, `Intensity`, `ReviewType`) are cleanly defined with `value` fields, `toDbString()`, and `fromDbString()` with `orElse` guards. `User`, `Meal`, `CardioSession`, and `AIReview` now use them. `MockData` is updated accordingly. Screens use enum equality (`reviewType == ReviewType.dailyWorkout`, `mealType == type`) — no lingering string comparisons found.

**2. copyWith and operator== (models.dart)**
`User`, `Meal`, `CardioSession`, and `AIReview` have correct `copyWith` and `operator==`/`hashCode` overrides. The XOR-chain `hashCode` is acceptable at prototype scale (collision risk is low for these field counts). Note that `WorkoutFeedback` and `MuscleRecoveryState` — two classes that are also mutated at runtime — still lack `copyWith` and `operator==`.

**3. AppColors.getRecoveryColor (colors.dart)**
Correctly implemented as a static method using `Color.lerp`. The `muscle_recovery_screen.dart` SilhouettePainter and focus card both call `AppColors.getRecoveryColor`, eliminating the duplication. The inline color constants inside `workout_feedback_screen.dart`'s `_getLadderColor` are still separate but serve a distinct purpose (blue-to-red RPE gradient vs. recovery gradient), so this is acceptable.

**4. KineticProfileAvatar widget (kinetic_profile_avatar.dart)**
Well-constructed. `Image.network` with a proportional `CircularProgressIndicator` loading builder and an `Icons.person` error fallback. `Clip.antiAlias` on the outer `Container` correctly clips the network image to the circle shape. It is a `const`-constructable `StatelessWidget`. Dashboard, Routines, Nutrition, Cardio, and AI Reviews screens all use it.

**5. Router safe casting (app_router.dart:53–62)**
`(extra?['totalVolumeKg'] as num?)?.toDouble()` correctly handles both `int` and `double` from callers. `List<String>.from(extra?['affectedMuscleGroups'] as List? ?? const [...])` is safe. Fallback defaults remain (duration 48, volume 7420) — these are intentional scaffolding and documented as such.

**6. Timer implementation (active_workout_screen.dart)**
`Timer.periodic` fires each second, decrements `_restTimeRemaining`, and auto-cancels at zero. `dispose()` calls `_timer?.cancel()`. The `-15s`/`+15s` `GestureDetector` wrappers call `_adjustRestTime`. `Semantics` labels are present on both buttons.

**7. Map-based set completion (active_workout_screen.dart:17, 199–202)**
`Map<String, List<bool>> _exerciseCompletedSetsMap` initialized empty. `putIfAbsent` lazily creates a `List.filled(exercise.sets, false)` per exercise, keyed by `exerciseId`. This correctly handles any number of sets and retains state across exercise navigation. The crash is fixed.

**8. _notesController disposed (workout_feedback_screen.dart:49–52)**
`dispose()` override present, calls `_notesController.dispose()` before `super.dispose()`.

**9. mounted guard (workout_feedback_screen.dart:190)**
`if (!mounted) return;` correctly placed before `context.go('/workouts')` in `_saveFeedback`.

**10. Duplicate map keys (muscle_recovery_screen.dart)**
`_muscleAdvice` and `_muscleDescriptions` now use clean lowercase space-separated keys (`'rear delts'`, `'lower back'`). Both lookup sites call `.toLowerCase().replaceAll('_', ' ')` before indexing, so `MuscleRecoveryState.muscleGroup` values with either form resolve correctly.

**11. LayoutBuilder on silhouettes (muscle_recovery_screen.dart:603–649)**
`LayoutBuilder` now derives `width` (capped at 140) and `height` as `width * (356.0/140.0)`. The `CustomPaint` and `GestureDetector` both use these dimensions. The internal `_detectMuscleTapped` normalisation uses the same derived `width`/`height`.

**12. Navigation unification (active_workout_screen.dart, workout_feedback_screen.dart)**
`Navigator.pop` replaced with `context.pop()` in `ActiveWorkoutScreen`'s AppBar close button. Feedback screen back button uses `context.canPop() ? context.pop() : context.go('/workouts')` — correct pattern.

**13. Semantics (active_workout_screen.dart, workout_feedback_screen.dart)**
Timer buttons have `Semantics(button: true, label: '...')`. Set-row checkboxes have `Semantics(label: 'Complete set $setNum', checked: isDone)`. RPE ladder bars have `Semantics(button: true, label: 'RPE Level $level: ${_rpeLevels[level]?.tag}', selected: isSelected)`. Silhouette `CustomPaint` has a descriptive Semantics label.

**14. Calendar touch targets (workouts_routines_screen.dart:142–144)**
`SizedBox(width: 48, ...)` wraps each day column, and `GestureDetector` uses `HitTestBehavior.opaque` — correct approach. The day-label text + 8dp gap + 36dp circle total ~54dp of vertical hit area, which passes the 48dp minimum.

---

## REMAINING GAPS — Fixes that are incomplete or partially applied

### Gap 1 — Timer starts unconditionally on `initState`, not on set completion (active_workout_screen.dart:27)

**Severity: Medium — UX regression**

`_startTimer()` is called in `initState`, so the rest-period countdown begins the moment the screen loads — before the user has completed any set. A user who opens the exercise screen will see the timer immediately counting down from 60 s to zero without having done any work. The intent from the plan was a rest timer that triggers after a set is marked complete, not on screen entry.

```dart
// Current (wrong): timer runs from moment screen loads
@override
void initState() {
  super.initState();
  _startTimer();  // fires immediately
}
```

The fix is to remove `_startTimer()` from `initState` and instead call it from the set-completion `onTap`:

```dart
// In _buildSetRow GestureDetector.onTap:
setState(() {
  setsList[setNum - 1] = !setsList[setNum - 1];
  if (setsList[setNum - 1]) {
    _restTimeRemaining = _totalRestDuration;
    _startTimer();
  }
});
```

Also reset `_restTimeRemaining` to `_totalRestDuration` when the timer restarts, otherwise the timer carries over the stale value from the previous set.

---

### Gap 2 — `_adjustRestTime` has a stale `_timer` check race condition (active_workout_screen.dart:56–58)

**Severity: Low — edge-case logic bug**

```dart
void _adjustRestTime(int seconds) {
  setState(() {
    _restTimeRemaining = (_restTimeRemaining + seconds).clamp(0, 999);
    if (_restTimeRemaining > _totalRestDuration) {
      _totalRestDuration = _restTimeRemaining;
    }
  });
  if (_restTimeRemaining > 0 && (_timer == null || !_timer!.isActive)) {
    _startTimer();    // reading _restTimeRemaining after setState is fine on same isolate
  }
}
```

The `_restTimeRemaining` read outside `setState` is technically safe (same isolate, sync), but the condition `_timer == null || !_timer!.isActive` is evaluated against the old `_timer` reference because `_startTimer()` itself calls `_timer?.cancel()` and reassigns. If the timer has just expired and `_restTimeRemaining` was clamped to 0 then incremented, `_timer!.isActive` will be `false`, so `_startTimer` is correctly called — but `_restTimeRemaining` at this point reflects the post-`setState` value only because Flutter's `setState` is synchronous within a single frame. This is currently safe but brittle; moving the timer-restart logic inside `setState` would be cleaner.

---

### Gap 3 — `Skip feedback` button still uses `context.go('/workouts')` without `mounted` guard or `canPop` pattern (workout_feedback_screen.dart:603)

**Severity: Low — inconsistency**

The `_saveFeedback` path has the `!mounted` guard, but the "Skip feedback" `TextButton` at line 603 calls `context.go('/workouts')` directly inside `onPressed`. This is synchronous so there is no async gap, meaning it cannot technically fire after disposal — but it is inconsistent with the fix applied to `_saveFeedback` and with the back-button pattern (`canPop ? pop : go`). The skip button should use the same `canPop` fallback pattern as the close button or at minimum just `context.pop()`.

---

## NEW ISSUES found in this pass

### New Issue 1 — `_totalRestDuration` resets upward but never resets downward (active_workout_screen.dart:52–54)

**Severity: Medium — UX defect**

```dart
if (_restTimeRemaining > _totalRestDuration) {
  _totalRestDuration = _restTimeRemaining;
}
```

`_totalRestDuration` is used as the denominator for the circular progress indicator. It ratchets upward when the user taps `+15s` but is never reset when a new set begins or when the timer runs to zero. After a long session with multiple `+15s` taps, the arc progress will appear nearly empty even for a full 60 s rest period.

Fix: reset `_totalRestDuration = _restTimeRemaining;` (or `= 60`) each time a new rest period starts.

---

### New Issue 2 — `WorkoutFeedback` and `MuscleRecoveryState` lack `copyWith`/`operator==` despite being mutated at runtime (models.dart:554–603, 576–603)

**Severity: Medium — consistency gap, will cause silent bugs when state management is introduced**

The fix applied `copyWith` and `operator==` to `User`, `Meal`, `CardioSession`, and `AIReview`. However `MuscleRecoveryState` is the model most actively mutated at runtime — `_saveFeedback` creates new instances and replaces list entries — and it still has neither. `WorkoutFeedback` is also missing both. When real state management is wired this will cause stale-reference bugs.

---

### New Issue 3 — `SilhouettePainter.shouldRepaint` compares `List` by identity, not by value (muscle_recovery_screen.dart:1299–1303)

**Severity: Medium — unnecessary full repaints or missed repaints**

```dart
@override
bool shouldRepaint(covariant SilhouettePainter oldDelegate) {
  return oldDelegate.isAnterior != isAnterior ||
      oldDelegate.selectedMuscle != selectedMuscle ||
      oldDelegate.states != states;  // identity check on List
}
```

`oldDelegate.states != states` compares `List<MuscleRecoveryState>` by reference. Since `MockData.muscleRecoveryStates` is the same `List` object after mutation (elements are replaced in-place via index assignment), this identity comparison always returns `false` after `_saveFeedback` updates a state — meaning the silhouette will never repaint after the user submits feedback. The correct approach is to implement `operator==` on `MuscleRecoveryState` and use `listEquals` from `foundation.dart`, or to pass an immutable copy of the list.

---

### New Issue 4 — Calendar touch target width is met but height is not guaranteed (workouts_routines_screen.dart:142–192)

**Severity: Low — accessibility gap persists**

The `SizedBox(width: 48)` satisfies the horizontal 48 dp minimum. However the total height of the cell — `labelText (≈13px) + SizedBox(8) + Container(36)` — computes to approximately 57px of visual content, but the hit area is `mainAxisSize: MainAxisSize.min` on the `Column`, so it is constrained to the natural content height with no explicit `height` constraint. On devices with large system font scaling (e.g., 1.3× text scale), the label text can grow beyond 13px, pushing the total above 48dp. But at default scale, the 36dp circle is itself below the 48dp tap target for the date number specifically. The Material guidance applies to the tappable element, not just the outer container. The inner `Container(width: 36, height: 36)` is still the visually distinct tap affordance and remains below 48dp. Consider using a `Container(width: 48, height: 48)` for the date circle or wrapping in an `IconButton`-style approach.

---

### New Issue 5 — `KineticProfileAvatar` has no `Semantics` wrapper (kinetic_profile_avatar.dart)

**Severity: Low — accessibility**

The new widget correctly renders a fallback icon, but it carries no `Semantics` annotation. A screen reader user cannot tell whether the circular element is a navigation control, a decoration, or a profile image. Add:

```dart
Semantics(
  label: 'Profile photo',
  image: true,
  child: Container(...),
)
```

---

### New Issue 6 — `LayoutBuilder` in `_buildSilhouetteColumn` gives `constraints.maxWidth == 0` on first build in some layout contexts (muscle_recovery_screen.dart:603–605)

**Severity: Low — potential layout issue on web/desktop**

```dart
final double width = (constraints.maxWidth > 140.0) ? 140.0 : constraints.maxWidth;
```

When `constraints.maxWidth` is `double.infinity` (e.g., if the `LayoutBuilder` is placed directly in an unconstrained `Row`), the cap at 140 saves it. However, if `constraints.maxWidth` is 0 (a first-frame unbounded child), `height` becomes 0 and the painter renders nothing. The `Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly)` parent constrains the `LayoutBuilder`, so this is typically safe on mobile, but on desktop or in tests with infinite-width containers it can silently render nothing. Add a `max(width, 40.0)` floor:

```dart
final double width = (constraints.maxWidth.isInfinite || constraints.maxWidth > 140.0)
    ? 140.0
    : constraints.maxWidth.clamp(40.0, 140.0);
```

---

### New Issue 7 — `_muscleAdvice` lookup normalises by `.replaceAll('_', ' ')` but `MockData` uses title-case muscle group names (muscle_recovery_screen.dart:556)

**Severity: Low — silent advice silently falls back to "Train when ready."**

```dart
_muscleAdvice[state.muscleGroup.toLowerCase().replaceAll('_', ' ')] ?? "Train when ready."
```

`MockData.muscleRecoveryStates` uses `'Rear Delts'`, `'Lower Back'`, `'Lats'`, etc. — title case. After `.toLowerCase()` these become `'rear delts'`, `'lower back'`, `'lats'` — correctly matching the map keys. This is actually fine for the current data. The gap is that the normalisation is only applied at lookup time, not at construction time. If a future data source sends `'rear_delts'` (snake_case), the `.replaceAll('_', ' ')` handles it. The identical normalisation also needs to be applied in `_muscleDescriptions` — it is, on line 760. Both are consistent and correct. No action needed, but worth a comment explaining the normalisation strategy.

---

### New Issue 8 — `_buildSetRow` does not check for empty set list before indexing (active_workout_screen.dart:199–203)

**Severity: Low — defensive programming**

```dart
final setsList = _exerciseCompletedSetsMap.putIfAbsent(
  exercise.exerciseId,
  () => List.filled(exercise.sets, false),
);
final bool isDone = setsList[setNum - 1];
```

`exercise.sets` could theoretically be 0 (e.g., a corrupt mock record), which would produce an empty list, and `setsList[0 - 1]` would throw. The `List.generate(exercise.sets, ...)` call in `_buildSetTable` already guards against rendering rows for a 0-set exercise, so this is a theoretical edge case — but a `assert(exercise.sets > 0)` or a null check on `setsList.isEmpty` would be defensive.

---

## Design Critique

The visual quality of the new `KineticProfileAvatar` is consistent with the codebase's design language — the `CircularProgressIndicator` loading state uses `AppColors.primary` and proportional sizing, and the `Icons.person` fallback matches the surface hierarchy.

One design gap: the avatar loading shimmer is a `CircularProgressIndicator`, which is an indeterminate spinner. For a profile image that has a known size and container, a shimmer placeholder (a solid `AppColors.surfaceContainerHighest` fill or an animated gradient) would be more consistent with the editorial, minimal aesthetic of the app. The spinner is functional but slightly jarring in a dark, typography-first UI.

The `drag or tap` hint text on the RPE ladder still refers to drag interaction that does not exist. This is a carry-over from the original design — adding a `HorizontalDragUpdate` gesture recognizer to the RPE row `Container` would complete the implied interaction and improve usability.

The workout timer's circular progress ring uses `_totalRestDuration` as the denominator (fixed at construction time, ratchets up). Because of Gap 1 (timer starts on load rather than on set completion), users currently see the ring drain on entry. When Gap 1 is fixed, the ring will behave correctly — but New Issue 1 (`_totalRestDuration` never resets) must also be fixed to prevent the ring from appearing nearly full after the first `+15s` tap in a long session.

---

## Positive Observations

- The enum definitions are idiomatic Dart: `const` constructors, value fields, named factory `fromDbString` with `orElse` fallbacks, and `toDbString` for round-trip serialisation. This is the right pattern to use before backend integration.
- `putIfAbsent` for the set-completion map is exactly the right idiom — lazy initialisation per exercise without requiring an `initState` traversal of the full routine.
- The `LayoutBuilder` approach for the silhouette correctly preserves the 140:356 aspect ratio via `width * (356.0 / 140.0)` and threads the derived `width`/`height` into both the `GestureDetector` hit-normalisation and the `CustomPaint` size. This is a genuine improvement over the prior hardcoded approach.
- `AppColors.getRecoveryColor` eliminates the duplicated lerp logic cleanly. Placing it as a `static` method on `AppColors` (rather than a top-level function or a mixin) is idiomatic for a design-token class.
- `context.canPop() ? context.pop() : context.go('/workouts')` in the feedback screen's close button is the correct GoRouter idiom for screens that can be reached via push or direct navigation.
- Navigation in `active_workout_screen.dart` consistently uses GoRouter: `context.pop()` for close, `context.go()` for the finish action.
