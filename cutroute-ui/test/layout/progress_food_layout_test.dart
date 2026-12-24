import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/features/nutrition/nutrition_providers.dart';
import 'package:cutroute/features/weight/weight_providers.dart';
import 'package:cutroute/screens/progress_screen.dart';
import '../test_utils/fake_backend.dart';
import '../test_utils/layout_harness.dart';

ProviderContainer _makeContainer(FakeBackend backend) {
  final today = DateTime(2026, 12, 22, 10, 0);
  backend.serverTodayOverride = today;
  final store = InMemoryTokenStore(
    const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
  );
  final container = ProviderContainer(
    overrides: [
      tokenStoreProvider.overrideWithValue(store),
      timezoneProvider.overrideWithValue(() async => 'UTC'),
      nutritionClockProvider.overrideWithValue(() => today),
      weightClockProvider.overrideWithValue(() => today),
    ],
  );
  container.read(apiClientProvider).dio.httpClientAdapter = backend;
  return container;
}

Map<String, dynamic> _meal(
  String id,
  String date,
  int cal,
  double pro,
  double? fiber,
) => {
  'id': id,
  'user_id': 'a@test.com',
  'name': 'Meal',
  'calories': cal,
  'protein_g': pro,
  'carbs_g': 200.0,
  'fat_g': 60.0,
  'fiber_g': fiber,
  'meal_type': 'lunch',
  'date': date,
  'source': 'manual',
  'logged_at': '${date}T12:00:00Z',
  'created_at': '${date}T12:00:00Z',
  'updated_at': '${date}T12:00:00Z',
};

void main() {
  for (final size in [const Size(390, 844), const Size(360, 640)]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets(
        'Progress Food loaded layout clean at ${size.width.toInt()}x${size.height.toInt()} @ ${scale}x',
        (tester) async {
          final user = FakeUser(
            email: 'a@test.com',
            accessToken: 'tok-a',
            profile: {
              'daily_calorie_target': 2100,
              'daily_protein_target_g': 180,
              'daily_carbs_target_g': 210,
              'daily_fat_target_g': 60,
            },
            weightTrendOverride: {
              'points': [
                {'date': '2026-12-01', 'weight_kg': 83.4, 'trend_kg': 83.4},
                {'date': '2026-12-21', 'weight_kg': 82.4, 'trend_kg': 82.7},
              ],
              'trend_kg': 82.7,
              'latest_weight_kg': 82.4,
              'latest_date': '2026-12-21',
              'stale': false,
              'average_7d_kg': 82.8,
              'weekly_rate_kg': -0.5,
              'changes': const <Map<String, dynamic>>[],
              'target_weight_kg': 78.0,
              'to_target_kg': 4.7,
              'target_reached': false,
              'pace': null,
              'projection': const {
                'date': null,
                'reason': 'need_weigh_ins',
                'weigh_ins_needed': 1,
                'days_needed': 0,
              },
            },
            meals: [
              _meal('m1', '2026-12-05', 2200, 165, 22),
              _meal('m2', '2026-12-16', 2000, 170, 20),
              _meal('m3', '2026-12-18', 2150, 180, null),
              _meal('m4', '2026-12-21', 2180, 175, 28),
            ],
          );
          final backend = FakeBackend([user]);
          final container = _makeContainer(backend);
          addTearDown(container.dispose);

          await pumpAtScale(
            tester,
            const ProgressScreen(),
            width: size.width,
            height: size.height,
            textScale: scale,
            container: container,
          );
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Food'));
          await tester.tap(find.text('Food'));
          await tester.pumpAndSettle();
          expectNoOverflow(tester);

          expectMinTapTarget(tester, find.byKey(const Key('food-range-4w')));
          expectMinTapTarget(tester, find.byKey(const Key('food-range-12w')));
          expectMinTapTarget(tester, find.byKey(const Key('food-range-1y')));

          await tester.tap(find.byKey(const Key('food-range-1y')));
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
        },
      );
    }
  }
}
