# Flutter UI Implementation Plan - Code Review Fixes

This implementation plan outlines the fixes and improvements for the issues identified in the Flutter UI review. The goals are to resolve critical crashes, memory leaks, and unsafe casting, while aligning navigation patterns, removing static hardcodings, and improving accessibility (semantics and touch target sizing).

---

## User Review Required

> [!IMPORTANT]
> **Data Model Enums**
> We are migrating raw string-typed enum fields in `models.dart` to native Dart enums. Extension methods will handle DB string conversion. If any other files outside this review depend on raw string equality for these models, they will need updates.

> [!NOTE]
> **Navigation Pattern Unification**
> We are standardizing on GoRouter navigation (`context.pop()` and `context.push()`) rather than mixing `Navigator.pop` and `context.go(...)` for historical/back button navigations.

---

## Proposed Changes

### 1. Data Models and Color System
We will update models with enums, equality checks, and copyWith, and unify color mapping.

#### [MODIFY] [models.dart](file:///e:/Gen%20AI%20Projects/CutRoute/cutroute-ui/lib/core/models/models.dart)
- Define Dart enums:
  - `GoalType` (`trackingOnly`, `goalOriented`)
  - `Goal` (`loseFat`, `loseWeight`, `hypertrophy`, `maintenance`)
  - `ActivityLevel` (`sedentary`, `lightlyActive`, `moderatelyActive`, `veryActive`, `athlete`)
  - `MealType` (`breakfast`, `snack`, `lunch`, `dinner`)
  - `ActivityType` (`walking`, `running`, `cycling`, `swimming`, `other`)
  - `Intensity` (`low`, `moderate`, `high`)
  - `ReviewType` (`dailyWorkout`, `dailyMeal`, `weekly`)
- Implement `toDbString()` and `fromDbString()` conversion helpers for all enums.
- Update data classes (`User`, `Meal`, `CardioSession`, `AIReview`) to use these enums instead of raw strings.
- Add `copyWith` and `operator ==` overrides to support reactive UI state management.
- Update `MockData` declarations to match new enum types.

#### [MODIFY] [colors.dart](file:///e:/Gen%20AI%20Projects/CutRoute/cutroute-ui/lib/core/theme/colors.dart)
- Add a shared static color mapping helper `AppColors.getRecoveryColor(double pct)` to eliminate duplicated color logic:
  ```dart
  static Color getRecoveryColor(double pct) {
    if (pct < 50.0) {
      double t = pct / 50.0;
      return Color.lerp(const Color(0xFFDE7062), const Color(0xFFFCD09A), t)!;
    } else {
      double t = (pct - 50.0) / 50.0;
      return Color.lerp(const Color(0xFFFCD09A), const Color(0xFFADD19A), t)!;
    }
  }
  ```

---

### 2. Generic UI Widgets
Introduce a reusable profile image widget to solve hardcoded image loads and provide proper fallbacks.

#### [NEW] [kinetic_profile_avatar.dart](file:///e:/Gen%20AI%20Projects/CutRoute/cutroute-ui/lib/core/widgets/kinetic_profile_avatar.dart)
- Create a reusable avatar widget:
  - Takes `imageUrl` and `size`.
  - Uses `Image.network` with `errorBuilder` returning an `Icons.person` placeholder.
  - Includes a `loadingBuilder` displaying a subtle `CircularProgressIndicator` during fetch.
- Update all screens loading user avatars (Dashboard, Routines, nutrition, etc.) to use this widget.

---

### 3. Router and Navigation
Ensure safe router argument extraction and uniform navigation.

#### [MODIFY] [app_router.dart](file:///e:/Gen%20AI%20Projects/CutRoute/cutroute-ui/lib/core/router/app_router.dart)
- Safe cast `state.extra` in the `/workout-feedback` route.
- Parse `totalVolumeKg` safely using `(extra['totalVolumeKg'] as num?)?.toDouble()`.
- Convert the muscle groups list safely using `List<String>.from(extra['affectedMuscleGroups'] as List)`.
- Use consistent default fallbacks if `state.extra` is entirely null.

---

### 4. Active Workout & Feedback Screens
Resolve the completion sets size bug, controllers memory leaks, and add timer functionality.

#### [MODIFY] [active_workout_screen.dart](file:///e:/Gen%20AI%20Projects/CutRoute/cutroute-ui/lib/screens/active_workout_screen.dart)
- **Fix Crash**: Replace the flat `_completedSets` array (size 4) with a session state map `Map<String, List<bool>> _exerciseCompletedSets = {}` initialized dynamically for each exercise (`exercise.sets` size). This prevents out-of-bounds crashes and retains checked status when navigating back and forth between exercises.
- **Unify Navigation**: Replace `Navigator.pop(context)` with `context.pop()`.
- **Functional Timer**:
  - Convert the rest timer to be reactive using a standard `Timer` running every second.
  - Bind `_buildTimerAction` buttons (`-15s` and `+15s`) to gesture handlers that add/remove time from the active rest interval, clamping to a minimum of 0 seconds.
- **Accessibility**: Add `Semantics` tags to timer control buttons and exercise progress elements.

#### [MODIFY] [workout_feedback_screen.dart](file:///e:/Gen%20AI%20Projects/CutRoute/cutroute-ui/lib/screens/workout_feedback_screen.dart)
- **Memory Leak**: Implement the `dispose()` method and call `_notesController.dispose()`.
- **Async Navigation Guard**: Wrap `context.go('/workouts')` in `_saveFeedback` with a `if (!mounted) return` guard.
- **Unify Navigation**: Replace hardcoded `context.go('/workouts')` back-button controls with `context.pop()` (or a safe GoRouter pop mechanism).
- **Domain Logic Separation**: Highlight RPE calculations for future extraction into a separate backend/frontend business service layer.
- **Accessibility**: Add `Semantics` tags to the 1-10 RPE ladder bars.

---

### 5. Muscle Recovery Screen
Unify duplicate keys, make silhouette measurements responsive, and enlarge touch targets.

#### [MODIFY] [muscle_recovery_screen.dart](file:///e:/Gen%20AI%20Projects/CutRoute/cutroute-ui/lib/screens/muscle_recovery_screen.dart)
- **Deduplicate Keys**: Unify `'rear delts'` vs `'rear_delts'` and `'lower back'` vs `'lower_back'` in `_muscleAdvice` and `_muscleDescriptions` maps. Use a clean `.replaceAll('_', ' ')` inside lookup methods.
- **Color Method**: Replace local `_getPctColor` method with `AppColors.getRecoveryColor`.
- **Responsive Layout**: Wrap the CustomPaint silhouettes inside a `LayoutBuilder` to derive the scaling factors dynamically from the parent constraints instead of using hardcoded 140x356.
- **Touch Target**: Wrap the calendar day cells in a transparent touch detector expanded to at least 48x48dp to satisfy Material accessibility guidelines.
- **Accessibility**: Add `Semantics` tags around the CustomPaint silhouettes and legend items.

---

## Verification Plan

### Manual Verification
- **Run app**: Execute `flutter run` on a device/simulator.
- **Crash Test**: Start a routine with an exercise having >4 sets. Verify we can complete sets and navigate between exercises without crashes.
- **Memory Profiler**: Use DevTools Memory tab to verify `TextEditingController` is garbage collected upon feedback submission.
- **Touch Target Inspect**: Use the Flutter Inspector to verify calendar touch bounds are 48x48dp.
- **TalkBack / VoiceOver**: Turn on system accessibility screen reader and verify all buttons, selectors, and the recovery silhouette announce their purpose.
- **Network Resilience**: Test loading screens offline to confirm fallback avatars render correctly instead of throwing exceptions.
