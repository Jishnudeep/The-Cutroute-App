import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../screens/workouts_routines_screen.dart';
import '../cardio/cardio_providers.dart';
import '../lifts/lift_providers.dart';
import '../nutrition/nutrition_providers.dart';
import '../profile/profile_repository.dart';
import '../recovery/recovery_providers.dart';
import '../reviews/review_providers.dart';
import '../routines/routine_editor_controller.dart';
import '../routines/routine_list_controller.dart';
import '../today/today_providers.dart';
import '../weight/weight_providers.dart';
import '../workouts/active_workout_controller.dart';
import '../workouts/rest_alert.dart';
import '../workouts/workout_detail_providers.dart';
import '../workouts/workout_progress_providers.dart';

/// Throws away everything one person's session left in memory, so the next
/// person on this device starts from a clean slate: the routine list and the
/// routine editor draft, the workout in progress (and its rest timer), the
/// resume card, the calendar, recovery and the saved profile.
///
/// Every provider that holds data for the signed-in user belongs in this list.
/// Stateless ones (repositories, the API client) do not.
void resetUserScopedProviders(Ref ref) {
  ref.read(restAlertProvider).cancel();
  ref.invalidate(activeWorkoutControllerProvider);
  ref.invalidate(restTimerProvider);
  ref.invalidate(activeWorkoutSessionProvider);
  ref.invalidate(routineListControllerProvider);
  ref.invalidate(routineEditorControllerProvider);
  ref.invalidate(workoutCalendarProvider);
  ref.invalidate(muscleRecoveryProvider);
  ref.invalidate(recoveryHistoryProvider);
  ref.invalidate(profileProvider);
  ref.invalidate(profilePlanControllerProvider);
  ref.invalidate(selectedNutritionDateProvider);
  ref.invalidate(nutritionDayControllerProvider);
  ref.invalidate(dailyMealsProvider);
  ref.invalidate(cardioControllerProvider);
  ref.invalidate(reviewsControllerProvider);
  ref.invalidate(liftHistoryProvider);
  ref.invalidate(liftsListProvider);
  ref.invalidate(workoutDetailProvider);
  ref.invalidate(workoutStatsProvider);
  ref.invalidate(workoutMonthCalendarProvider);
  ref.invalidate(progressStepsHistoryProvider);
  ref.invalidate(progressCardioHistoryProvider);
  ref.invalidate(weightTrendProvider);
  ref.invalidate(latestWeightLogProvider);
  ref.invalidate(weightHistoryProvider);
  ref.invalidate(selectedTodayDateProvider);
  ref.invalidate(todayWeekStripProvider);
  ref.invalidate(todaySummaryProvider);
  ref.invalidate(todayMealsProvider);
  ref.invalidate(todayRecentMealsProvider);
  ref.invalidate(todayCardioSessionsProvider);
  ref.invalidate(todayStepsProvider);
}
