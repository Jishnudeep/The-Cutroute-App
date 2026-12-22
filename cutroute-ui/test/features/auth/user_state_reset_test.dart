import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/utils/consent_store.dart';
import 'package:cutroute/features/auth/auth_controller.dart';
import 'package:cutroute/features/lifts/lift_providers.dart';
import 'package:cutroute/features/nutrition/meal_photo_draft_store.dart';
import 'package:cutroute/features/nutrition/photo_consent_store.dart';
import 'package:cutroute/features/recovery/recovery_providers.dart';
import 'package:cutroute/features/reviews/review_providers.dart';
import 'package:cutroute/features/weight/weight_providers.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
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
            'start_time': '2026-12-15T17:00:00',
            'end_time': '2026-12-15T18:00:00',
            'status': 'completed',
            'local_date': '2026-12-15',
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
      );

      final backend = FakeBackend([userA, userB]);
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
      addTearDown(liftSub.close);
      addTearDown(detailSub.close);
      addTearDown(recoveryHistSub.close);
      addTearDown(weightTrendSub.close);
      addTearDown(latestWeightSub.close);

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
      expect(aHistory.single.est1rmKg, 175.0);
      expect(aDetail.routineName, 'Alice Push');
      expect(aRecHist.single.routineName, 'Alice Push');
      expect(aTrend.trendKg, 82.4);
      expect(aLatestWeight?.weightKg, 82.4);

      final auth = container.read(authControllerProvider.notifier);
      await auth.signOut();
      await auth.signIn('b@test.com', 'password');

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
      expect(bHistory.single.est1rmKg, 53.0);
      expect(bDetail.routineName, 'Bob Legs');
      expect(bRecHist.single.routineName, 'Bob Legs');
      expect(bTrend.trendKg, 64.0);
      expect(bLatestWeight?.weightKg, 64.0);
    },
  );
}
