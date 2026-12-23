import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/utils/consent_store.dart';
import 'package:cutroute/features/auth/auth_controller.dart';
import 'package:cutroute/features/lifts/lift_providers.dart';
import 'package:cutroute/features/nutrition/meal_photo_draft_store.dart';
import 'package:cutroute/features/nutrition/nutrition_providers.dart';
import 'package:cutroute/features/nutrition/photo_consent_store.dart';
import 'package:cutroute/features/recovery/recovery_providers.dart';
import 'package:cutroute/features/reviews/review_providers.dart';
import 'package:cutroute/features/today/today_providers.dart';
import 'package:cutroute/features/weight/weight_providers.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/features/workouts/workout_progress_providers.dart';
import '../../test_utils/fake_backend.dart';

void main() {
  test(
    'signing out and in as another person invalidates watched liftHistoryProvider and workoutDetailProvider',
    () async {
      final userA = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        exerciseHistory: {
          'ex-bench': [
            {
              'session_id': 'sa1',
              'local_date': '2026-12-15',
              'top_weight_kg': 150.0,
              'top_reps': 5,
              'est_1rm_kg': 175.0,
              'volume_kg': 3000.0,
              'is_pr': true,
              'sets': [
                {'set_number': 1, 'reps': 5, 'weight_kg': 150.0},
              ],
            },
          ],
        },
        workoutSessions: [
          {
            'id': 'w-shared',
            'routine_id': 'rt-1',
            'routine_name': 'Alice Push',
            'start_time': '2026-12-15T17:00:00',
            'end_time': '2026-12-15T18:00:00',
            'status': 'completed',
            'local_date': '2026-12-15',
            'duration_minutes': 60,
            'sets': const <Map<String, dynamic>>[],
          },
        ],
        weightLogs: [
          {
            'id': 'wa-1',
            'user_id': 'a@test.com',
            'weight_kg': 82.4,
            'date': '2026-12-22',
            'created_at': '2026-12-22T08:00:00',
            'updated_at': '2026-12-22T08:00:00',
          },
        ],
        meals: [
          {
            'id': 'ma-1',
            'user_id': 'a@test.com',
            'name': 'Alice Oats',
            'calories': 500,
            'protein_g': 20.0,
            'carbs_g': 70.0,
            'fat_g': 10.0,
            'fiber_g': 8.0,
            'meal_type': 'breakfast',
            'date': '2026-12-21',
            'source': 'manual',
            'logged_at': '2026-12-21T08:00:00Z',
            'created_at': '2026-12-21T08:00:00Z',
            'updated_at': '2026-12-21T08:00:00Z',
          },
        ],
        workoutStatsOverride: {
          'weeks': const <Map<String, dynamic>>[],
          'last_7_days': {
            'volume_kg': 12000.0,
            'sets': 20,
            'minutes': 60,
            'sessions': 2,
          },
          'muscles': const <Map<String, dynamic>>[],
          'first_workout_date': '2026-12-01',
        },
        liftsList: [
          {
            'exercise_id': 'ex-bench',
            'name': 'Alice Bench',
            'muscle_group': 'chest',
            'bodyweight': false,
            'points': [
              {
                'session_id': 'sa1',
                'local_date': '2026-12-15',
                'top_weight_kg': 150.0,
                'top_reps': 5,
              },
            ],
          },
        ],
        steps: [
          {
            'id': 'sa-step',
            'user_id': 'a@test.com',
            'step_count': 11000,
            'date': '2026-12-21',
            'created_at': '2026-12-21T20:00:00Z',
            'updated_at': '2026-12-21T20:00:00Z',
          },
        ],
        cardioSessions: [
          {
            'id': 'ca-1',
            'user_id': 'a@test.com',
            'activity_type': 'running',
            'intensity': 'moderate',
            'duration_minutes': 45,
            'date': '2026-12-21',
            'created_at': '2026-12-21T20:00:00Z',
            'updated_at': '2026-12-21T20:00:00Z',
          },
        ],
      );
      final userB = FakeUser(
        email: 'b@test.com',
        accessToken: 'tok-b',
        exerciseHistory: {
          'ex-bench': [
            {
              'session_id': 'sb1',
              'local_date': '2026-12-15',
              'top_weight_kg': 40.0,
              'top_reps': 10,
              'est_1rm_kg': 53.0,
              'volume_kg': 1200.0,
              'is_pr': false,
              'sets': [
                {'set_number': 1, 'reps': 10, 'weight_kg': 40.0},
              ],
            },
          ],
        },
        workoutSessions: [
          {
            'id': 'w-shared',
            'routine_id': 'rt-2',
            'routine_name': 'Bob Legs',
            'start_time': '2026-12-18T17:00:00',
            'end_time': '2026-12-18T18:00:00',
            'status': 'completed',
            'local_date': '2026-12-18',
            'duration_minutes': 45,
            'sets': const <Map<String, dynamic>>[],
          },
        ],
        weightLogs: [
          {
            'id': 'wb-1',
            'user_id': 'b@test.com',
            'weight_kg': 64.0,
            'date': '2026-12-22',
            'created_at': '2026-12-22T09:00:00',
            'updated_at': '2026-12-22T09:00:00',
          },
        ],
        meals: [
          {
            'id': 'mb-1',
            'user_id': 'b@test.com',
            'name': 'Bob Chicken',
            'calories': 850,
            'protein_g': 65.0,
            'carbs_g': 80.0,
            'fat_g': 20.0,
            'fiber_g': 5.0,
            'meal_type': 'lunch',
            'date': '2026-12-21',
            'source': 'manual',
            'logged_at': '2026-12-21T12:00:00Z',
            'created_at': '2026-12-21T12:00:00Z',
            'updated_at': '2026-12-21T12:00:00Z',
          },
        ],
        workoutStatsOverride: {
          'weeks': const <Map<String, dynamic>>[],
          'last_7_days': {
            'volume_kg': 4500.0,
            'sets': 10,
            'minutes': 30,
            'sessions': 1,
          },
          'muscles': const <Map<String, dynamic>>[],
          'first_workout_date': '2026-12-10',
        },
        liftsList: [
          {
            'exercise_id': 'ex-bench',
            'name': 'Bob Bench',
            'muscle_group': 'chest',
            'bodyweight': false,
            'points': [
              {
                'session_id': 'sb1',
                'local_date': '2026-12-15',
                'top_weight_kg': 40.0,
                'top_reps': 10,
              },
            ],
          },
        ],
        steps: [
          {
            'id': 'sb-step',
            'user_id': 'b@test.com',
            'step_count': 4000,
            'date': '2026-12-21',
            'created_at': '2026-12-21T20:00:00Z',
            'updated_at': '2026-12-21T20:00:00Z',
          },
        ],
        cardioSessions: [
          {
            'id': 'cb-1',
            'user_id': 'b@test.com',
            'activity_type': 'walking',
            'intensity': 'low',
            'duration_minutes': 20,
            'date': '2026-12-21',
            'created_at': '2026-12-21T20:00:00Z',
            'updated_at': '2026-12-21T20:00:00Z',
          },
        ],
      );

      final backend = FakeBackend([userA, userB])
        ..serverTodayOverride = DateTime(2026, 12, 22);
      final store = InMemoryTokenStore(
        const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
      );
      final container = ProviderContainer(
        overrides: [
          tokenStoreProvider.overrideWithValue(store),
          timezoneProvider.overrideWithValue(() async => 'UTC'),
          reviewConsentStoreProvider.overrideWithValue(
            InMemoryConsentStore(accepted: true),
          ),
          photoConsentStoreProvider.overrideWithValue(
            InMemoryPhotoConsentStore(accepted: true),
          ),
          mealPhotoDraftStoreProvider.overrideWithValue(
            InMemoryMealPhotoDraftStore(),
          ),
          nutritionClockProvider.overrideWithValue(
            () => DateTime(2026, 12, 22, 10, 0),
          ),
          workoutsClockProvider.overrideWithValue(
            () => DateTime(2026, 12, 22, 10, 0),
          ),
          todayClockProvider.overrideWithValue(
            () => DateTime(2026, 12, 22, 10, 0),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.read(apiClientProvider).dio.httpClientAdapter = backend;

      // Keep listeners alive just as mounted screens would.
      final liftSub = container.listen(
        liftHistoryProvider('ex-bench'),
        (_, _) {},
      );
      final detailSub = container.listen(
        workoutDetailProvider('w-shared'),
        (_, _) {},
      );
      final recoveryHistSub = container.listen(
        recoveryHistoryProvider,
        (_, _) {},
      );
      final weightTrendSub = container.listen(weightTrendProvider, (_, _) {});
      final latestWeightSub = container.listen(
        latestWeightLogProvider,
        (_, _) {},
      );
      final dailyMealsSub = container.listen(dailyMealsProvider, (_, _) {});
      final statsSub = container.listen(workoutStatsProvider, (_, _) {});
      final calSub = container.listen(
        workoutMonthCalendarProvider('2026-12'),
        (_, _) {},
      );
      final stepsSub = container.listen(
        progressStepsHistoryProvider,
        (_, _) {},
      );
      final cardioSub = container.listen(
        progressCardioHistoryProvider,
        (_, _) {},
      );
      final liftsSub = container.listen(liftsListProvider, (_, _) {});
      final todayStripSub = container.listen(todayWeekStripProvider, (_, _) {});
      final todaySummarySub = container.listen(todaySummaryProvider, (_, _) {});
      final weightHistorySub = container.listen(
        weightHistoryProvider,
        (_, _) {},
      );
      final todayMealsSub = container.listen(todayMealsProvider, (_, _) {});
      final todayRecentsSub = container.listen(
        todayRecentMealsProvider,
        (_, _) {},
      );
      final todayWorkoutsSub = container.listen(
        todayWorkoutsHistoryProvider,
        (_, _) {},
      );
      final todayCardioSub = container.listen(
        todayCardioSessionsProvider,
        (_, _) {},
      );
      final todayStepsSub = container.listen(todayStepsProvider, (_, _) {});
      addTearDown(liftSub.close);
      addTearDown(detailSub.close);
      addTearDown(recoveryHistSub.close);
      addTearDown(weightTrendSub.close);
      addTearDown(latestWeightSub.close);
      addTearDown(dailyMealsSub.close);
      addTearDown(statsSub.close);
      addTearDown(calSub.close);
      addTearDown(stepsSub.close);
      addTearDown(cardioSub.close);
      addTearDown(liftsSub.close);
      addTearDown(todayStripSub.close);
      addTearDown(todaySummarySub.close);
      addTearDown(weightHistorySub.close);
      addTearDown(todayMealsSub.close);
      addTearDown(todayRecentsSub.close);
      addTearDown(todayWorkoutsSub.close);
      addTearDown(todayCardioSub.close);
      addTearDown(todayStepsSub.close);

      final aHistory = await container.read(
        liftHistoryProvider('ex-bench').future,
      );
      final aDetail = await container.read(
        workoutDetailProvider('w-shared').future,
      );
      final aRecHist = await container.read(recoveryHistoryProvider.future);
      final aTrend = await container.read(weightTrendProvider.future);
      final aLatestWeight = await container.read(
        latestWeightLogProvider.future,
      );
      final aDailyMeals = await container.read(dailyMealsProvider.future);
      final aStats = await container.read(workoutStatsProvider.future);
      final aCal = await container.read(
        workoutMonthCalendarProvider('2026-12').future,
      );
      final aSteps = await container.read(progressStepsHistoryProvider.future);
      final aCardio = await container.read(
        progressCardioHistoryProvider.future,
      );
      final aLifts = await container.read(liftsListProvider.future);
      final aTodayStrip = await container.read(todayWeekStripProvider.future);
      final aTodaySummary = await container.read(todaySummaryProvider.future);
      final aWeightHist = await container.read(weightHistoryProvider.future);
      final aTodayMeals = await container.read(todayMealsProvider.future);
      final aTodayRecents = await container.read(
        todayRecentMealsProvider.future,
      );
      final aTodayWorkouts = await container.read(
        todayWorkoutsHistoryProvider.future,
      );
      final aTodayCardio = await container.read(
        todayCardioSessionsProvider.future,
      );
      final aTodaySteps = await container.read(todayStepsProvider.future);
      container
          .read(selectedTodayDateProvider.notifier)
          .select(DateTime(2026, 12, 20));
      expect(aHistory.single.est1rmKg, 175.0);
      expect(aDetail.routineName, 'Alice Push');
      expect(aRecHist.single.routineName, 'Alice Push');
      expect(aTrend.trendKg, 82.4);
      expect(aLatestWeight?.weightKg, 82.4);
      expect(aDailyMeals.single.calories, 500);
      expect(aStats.last7Days.volumeKg, 12000.0);
      expect(aCal, [DateTime(2026, 12, 15)]);
      expect(aSteps.single.stepCount, 11000);
      expect(aCardio.single.durationMinutes, 45);
      expect(aLifts.single.name, 'Alice Bench');
      expect(aTodayStrip.single.calories, 500);
      expect(aTodaySummary.consumed.calories, 0);
      expect(aWeightHist.single.weightKg, 82.4);
      expect(aTodayMeals, isEmpty);
      expect(aTodayRecents.single.name, 'Alice Oats');
      expect(aTodayWorkouts.single.routineName, 'Alice Push');
      expect(aTodayCardio.single.durationMinutes, 45);
      expect(aTodaySteps.single.stepCount, 11000);

      final auth = container.read(authControllerProvider.notifier);
      await auth.signOut();
      await auth.signIn('b@test.com', 'password');

      expect(
        container.read(selectedTodayDateProvider).selectedDay,
        DateTime(2026, 12, 22),
      );
      final bHistory = await container.read(
        liftHistoryProvider('ex-bench').future,
      );
      final bDetail = await container.read(
        workoutDetailProvider('w-shared').future,
      );
      final bRecHist = await container.read(recoveryHistoryProvider.future);
      final bTrend = await container.read(weightTrendProvider.future);
      final bLatestWeight = await container.read(
        latestWeightLogProvider.future,
      );
      final bDailyMeals = await container.read(dailyMealsProvider.future);
      final bStats = await container.read(workoutStatsProvider.future);
      final bCal = await container.read(
        workoutMonthCalendarProvider('2026-12').future,
      );
      final bSteps = await container.read(progressStepsHistoryProvider.future);
      final bCardio = await container.read(
        progressCardioHistoryProvider.future,
      );
      final bLifts = await container.read(liftsListProvider.future);
      final bTodayStrip = await container.read(todayWeekStripProvider.future);
      final bTodaySummary = await container.read(todaySummaryProvider.future);
      final bWeightHist = await container.read(weightHistoryProvider.future);
      final bTodayMeals = await container.read(todayMealsProvider.future);
      final bTodayRecents = await container.read(
        todayRecentMealsProvider.future,
      );
      final bTodayWorkouts = await container.read(
        todayWorkoutsHistoryProvider.future,
      );
      final bTodayCardio = await container.read(
        todayCardioSessionsProvider.future,
      );
      final bTodaySteps = await container.read(todayStepsProvider.future);
      expect(bHistory.single.est1rmKg, 53.0);
      expect(bDetail.routineName, 'Bob Legs');
      expect(bRecHist.single.routineName, 'Bob Legs');
      expect(bTrend.trendKg, 64.0);
      expect(bLatestWeight?.weightKg, 64.0);
      expect(bDailyMeals.single.calories, 850);
      expect(bStats.last7Days.volumeKg, 4500.0);
      expect(bCal, [DateTime(2026, 12, 18)]);
      expect(bSteps.single.stepCount, 4000);
      expect(bCardio.single.durationMinutes, 20);
      expect(bLifts.single.name, 'Bob Bench');
      expect(bTodayStrip.single.calories, 850);
      expect(bTodaySummary.consumed.calories, 0);
      expect(bWeightHist.single.weightKg, 64.0);
      expect(bTodayMeals, isEmpty);
      expect(bTodayRecents.single.name, 'Bob Chicken');
      expect(bTodayWorkouts.single.routineName, 'Bob Legs');
      expect(bTodayCardio.single.durationMinutes, 20);
      expect(bTodaySteps.single.stepCount, 4000);
    },
  );
}
