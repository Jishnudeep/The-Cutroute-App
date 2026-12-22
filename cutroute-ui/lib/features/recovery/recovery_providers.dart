import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../workouts/workout_models.dart';
import '../workouts/workout_repository.dart';

final muscleRecoveryProvider = FutureProvider.autoDispose<List<MuscleRecovery>>(
  (ref) async {
    final repo = ref.watch(workoutRepositoryProvider);
    return await repo.recovery();
  },
  retry: (_, _) => null,
);

/// Completed/recent workout history (365 days) used to pick the next routine
/// on the Recovery screen without blocking recovery advice.
final recoveryHistoryProvider =
    FutureProvider.autoDispose<List<WorkoutSession>>((ref) async {
      final repo = ref.watch(workoutRepositoryProvider);
      return await repo.history(days: 365);
    }, retry: (_, _) => null);
