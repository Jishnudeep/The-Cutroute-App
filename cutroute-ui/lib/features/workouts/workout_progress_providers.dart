import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../cardio/cardio_models.dart';
import '../cardio/cardio_repository.dart';
import 'training_progress_logic.dart';
import 'workout_detail_providers.dart';
import 'workout_models.dart';
import 'workout_repository.dart';

final workoutStatsProvider = FutureProvider.autoDispose<WorkoutStats>((
  ref,
) async {
  final repo = ref.watch(workoutRepositoryProvider);
  return await repo.stats(weeks: 52);
}, retry: (_, _) => null);

final workoutMonthCalendarProvider = FutureProvider.autoDispose
    .family<List<DateTime>, String>((ref, month) async {
      final repo = ref.watch(workoutRepositoryProvider);
      return await repo.calendar(month);
    }, retry: (_, _) => null);

final progressStepsHistoryProvider = FutureProvider.autoDispose<List<StepDay>>((
  ref,
) async {
  final repo = ref.watch(cardioRepositoryProvider);
  final today = ref.watch(workoutsClockProvider)();
  return await repo.listSteps(days: trainingHistoryQueryDays(today));
}, retry: (_, _) => null);

final progressCardioHistoryProvider =
    FutureProvider.autoDispose<List<CardioSession>>((ref) async {
      final repo = ref.watch(cardioRepositoryProvider);
      final today = ref.watch(workoutsClockProvider)();
      return await repo.listSessions(days: trainingHistoryQueryDays(today));
    }, retry: (_, _) => null);
