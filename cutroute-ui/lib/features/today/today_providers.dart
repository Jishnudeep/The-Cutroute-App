import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/utils/date_formatting.dart';
import '../cardio/cardio_models.dart';
import '../cardio/cardio_repository.dart';
import '../nutrition/meal_repository.dart';
import '../nutrition/nutrition_models.dart';
import '../nutrition/nutrition_providers.dart' show Clock;
import '../workouts/workout_models.dart';
import '../workouts/workout_repository.dart';
import 'today_logic.dart';

/// Clock provider for the Today screen; tests override this to step past
/// midnight or verify resume behavior.
final todayClockProvider = Provider<Clock>((ref) => DateTime.now);

class TodayDateState {
  final DateTime today;
  final DateTime selectedDay;
  final bool followingToday;

  const TodayDateState({
    required this.today,
    required this.selectedDay,
    required this.followingToday,
  });
}

class SelectedTodayDateNotifier extends Notifier<TodayDateState> {
  @override
  TodayDateState build() {
    final today = stripTime(ref.read(todayClockProvider)());
    return TodayDateState(
      today: today,
      selectedDay: today,
      followingToday: true,
    );
  }

  void select(DateTime day) {
    final today = stripTime(ref.read(todayClockProvider)());
    final earliest = earliestSelectableTodayDay(today);
    var effective = stripTime(day);
    if (effective.isAfter(today)) {
      effective = today;
    } else if (effective.isBefore(earliest)) {
      effective = earliest;
    }
    state = TodayDateState(
      today: today,
      selectedDay: effective,
      followingToday: effective == today,
    );
  }

  void step(int delta) {
    select(stepCalendarDay(state.selectedDay, delta));
  }

  /// Checks the device clock. If today moved past midnight, the week strip
  /// advances to the new 7-day window. If the user was looking at today,
  /// [selectedDay] moves too; if they were looking at a past day, it stays on
  /// that date.
  bool syncWithClock() {
    final today = stripTime(ref.read(todayClockProvider)());
    if (today == state.today) return false;
    final nextSelected = state.followingToday ? today : state.selectedDay;
    state = TodayDateState(
      today: today,
      selectedDay: nextSelected,
      followingToday: state.followingToday,
    );
    return true;
  }
}

final selectedTodayDateProvider =
    NotifierProvider.autoDispose<SelectedTodayDateNotifier, TodayDateState>(
      SelectedTodayDateNotifier.new,
    );

final todayWeekStripProvider = FutureProvider.autoDispose<List<DailyMealTotal>>(
  (ref) {
    ref.watch(selectedTodayDateProvider.select((s) => s.today));
    return ref.watch(mealRepositoryProvider).getDaily(days: 7);
  },
  retry: (_, _) => null,
);

final todaySummaryProvider = FutureProvider.autoDispose<DailySummary>((ref) {
  final selectedDay = ref.watch(
    selectedTodayDateProvider.select((s) => s.selectedDay),
  );
  return ref
      .watch(mealRepositoryProvider)
      .summaryForDate(formatWireDate(selectedDay));
}, retry: (_, _) => null);

final todayMealsProvider = FutureProvider.autoDispose<List<Meal>>((ref) {
  final selectedDay = ref.watch(
    selectedTodayDateProvider.select((s) => s.selectedDay),
  );
  return ref
      .watch(mealRepositoryProvider)
      .listForDate(formatWireDate(selectedDay));
}, retry: (_, _) => null);

final todayRecentMealsProvider = FutureProvider.autoDispose<List<Meal>>((ref) {
  ref.watch(selectedTodayDateProvider.select((s) => s.today));
  return ref.watch(mealRepositoryProvider).recent(limit: 2);
}, retry: (_, _) => null);

/// Covers today and the 29 selectable past days (plus 1-day slack).
final todayWorkoutsHistoryProvider =
    FutureProvider.autoDispose<List<WorkoutSession>>((ref) {
      ref.watch(selectedTodayDateProvider.select((s) => s.today));
      return ref.watch(workoutRepositoryProvider).history(days: 31);
    }, retry: (_, _) => null);

final todayCardioSessionsProvider =
    FutureProvider.autoDispose<List<CardioSession>>((ref) {
      ref.watch(selectedTodayDateProvider.select((s) => s.today));
      return ref.watch(cardioRepositoryProvider).listSessions(days: 31);
    }, retry: (_, _) => null);

final todayStepsProvider = FutureProvider.autoDispose<List<StepDay>>((ref) {
  ref.watch(selectedTodayDateProvider.select((s) => s.today));
  return ref.watch(cardioRepositoryProvider).listSteps(days: 31);
}, retry: (_, _) => null);
