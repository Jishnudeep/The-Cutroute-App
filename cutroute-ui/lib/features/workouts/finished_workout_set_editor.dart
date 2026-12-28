import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../auth/auth_controller.dart';
import '../lifts/lift_providers.dart';
import 'active_workout_controller.dart';
import 'workout_detail_providers.dart';
import 'workout_progress_providers.dart';
import 'workout_repository.dart';

/// Updates one set on a finished workout, then refreshes every provider whose
/// values are derived from logged sets (including the active workout's
/// "last time" values when a workout is in memory).
///
/// Captures [container], the repository, and the active workout notifier before
/// awaiting so the refresh still runs if the screen is closed mid-save. Stops
/// without touching any provider if the user signs out while the save is held.
///
/// Waits for [workoutDetailProvider] for [workoutId] to finish reloading before
/// returning so the edit sheet can keep its spinner until the new numbers are
/// ready. If only the reload fails, still returns `true` so the sheet closes
/// and the screen shows its normal error with retry.
Future<bool> updateFinishedWorkoutSet({
  required ProviderContainer container,
  required String workoutId,
  required String setId,
  required String exerciseId,
  required double weightKg,
  required int reps,
}) async {
  final repo = container.read(workoutRepositoryProvider);
  final activeNotifier = container.read(
    activeWorkoutControllerProvider.notifier,
  );
  final hasActiveWorkout =
      container.read(activeWorkoutControllerProvider).value != null;
  final initialAuth = container.read(authControllerProvider);
  var sessionChanged = false;
  final authSub = container.listen<AuthState>(authControllerProvider, (
    _,
    next,
  ) {
    if (next != initialAuth) {
      sessionChanged = true;
    }
  });

  try {
    await repo.updateSet(workoutId, setId, weightKg: weightKg, reps: reps);
    if (sessionChanged) return false;

    container.invalidate(workoutDetailProvider);
    container.invalidate(liftHistoryProvider);
    container.invalidate(liftsListProvider);
    container.invalidate(workoutStatsProvider);

    final prevFuture = hasActiveWorkout
        ? activeNotifier.reloadPrevious(exerciseId)
        : null;

    if (container.read(workoutDetailProvider(workoutId).exists)) {
      try {
        await container.read(workoutDetailProvider(workoutId).future);
      } catch (_) {
        // Reload failure does not undo the save; the screen shows its error
        // banner with retry.
      }
    }

    if (prevFuture != null) {
      await prevFuture;
    }
    return !sessionChanged;
  } finally {
    authSub.close();
  }
}
