import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'workout_models.dart';
import 'workout_repository.dart';

typedef WorkoutsClock = DateTime Function();

/// Clock provider for local day calculations on Workouts screens.
final workoutsClockProvider = Provider<WorkoutsClock>((ref) => DateTime.now);

final workoutDetailProvider = FutureProvider.autoDispose
    .family<WorkoutDetail, String>((ref, workoutId) async {
      final repo = ref.watch(workoutRepositoryProvider);
      return await repo.detail(workoutId);
    }, retry: (_, _) => null);
