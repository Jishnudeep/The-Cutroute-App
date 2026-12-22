import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/widgets/metric_charts.dart';
import 'package:cutroute/features/weight/weight_models.dart';
import 'package:cutroute/features/weight/weight_providers.dart';
import 'package:cutroute/screens/progress_screen.dart';
import '../test_utils/fake_backend.dart';
import '../test_utils/layout_harness.dart';

ProviderContainer _makeContainer(FakeBackend backend) {
  final store = InMemoryTokenStore(
    const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
  );
  final container = ProviderContainer(
    overrides: [
      tokenStoreProvider.overrideWithValue(store),
      timezoneProvider.overrideWithValue(() async => 'UTC'),
      weightClockProvider.overrideWithValue(() => DateTime(2026, 12, 22, 9, 0)),
    ],
  );
  container.read(apiClientProvider).dio.httpClientAdapter = backend;
  return container;
}

Map<String, dynamic> _loadedTrend() => {
  'points': [
    {'date': '2026-09-24', 'weight_kg': 89.2, 'trend_kg': 88.9},
    {'date': '2026-10-15', 'weight_kg': 87.5, 'trend_kg': 87.4},
    {'date': '2026-11-07', 'weight_kg': 85.4, 'trend_kg': 85.6},
    {'date': '2026-12-01', 'weight_kg': 83.9, 'trend_kg': 84.0},
    {'date': '2026-12-22', 'weight_kg': 82.4, 'trend_kg': 82.7},
  ],
  'trend_kg': 82.7,
  'latest_weight_kg': 82.4,
  'latest_date': '2026-12-22',
  'stale': false,
  'average_7d_kg': 82.8,
  'weekly_rate_kg': -0.5,
  'changes': [
    {'days': 7, 'change_kg': -0.5},
    {'days': 14, 'change_kg': -1.0},
    {'days': 30, 'change_kg': -2.1},
    {'days': 90, 'change_kg': -6.2},
  ],
  'target_weight_kg': 78.0,
  'to_target_kg': 4.7,
  'target_reached': false,
  'pace': {'status': 'on_pace', 'planned_weekly_rate_kg': -0.5},
  'projection': {
    'date': '2027-02-19',
    'reason': null,
    'weigh_ins_needed': 0,
    'days_needed': 0,
  },
};

void main() {
  for (final size in [const Size(390, 844), const Size(360, 640)]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets(
        'Progress Weight layout clean at ${size.width.toInt()}x${size.height.toInt()} @ ${scale}x',
        (tester) async {
          final user = FakeUser(
            email: 'a@test.com',
            accessToken: 'tok-a',
            weightTrendOverride: _loadedTrend(),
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
          expectNoOverflow(tester);

          // Range chips and FAB meet 48 dp minimum target
          expectMinTapTarget(tester, find.byKey(const Key('weight-range-30')));
          expectMinTapTarget(tester, find.byKey(const Key('weight-range-90')));
          expectMinTapTarget(tester, find.byKey(const Key('weight-range-all')));
          expectMinTapTarget(tester, find.byType(FloatingActionButton));

          // Open log-weight sheet and verify no overflow with keyboard open
          await tester.tap(find.byType(FloatingActionButton));
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
          expectMinTapTarget(
            tester,
            find.widgetWithText(ElevatedButton, 'Save'),
          );
        },
      );
    }
  }

  testWidgets(
    'WeightTrendChart maps dates on real time x axis and places target line at target y',
    (tester) async {
      final points = [
        WeightTrendPoint(
          date: DateTime(2026, 12, 1),
          weightKg: 84.0,
          trendKg: 84.0,
        ),
        WeightTrendPoint(
          date: DateTime(2026, 12, 2),
          weightKg: 83.8,
          trendKg: 83.8,
        ),
        // 7-day gap
        WeightTrendPoint(
          date: DateTime(2026, 12, 9),
          weightKg: 82.8,
          trendKg: 82.9,
        ),
      ];

      final x0 = weightChartDayOffset(points.first.date, points[0].date);
      final x1 = weightChartDayOffset(points.first.date, points[1].date);
      final x2 = weightChartDayOffset(points.first.date, points[2].date);
      expect(x0, 0.0);
      expect(x1, 1.0);
      expect(x2, 8.0);
      expect(x2 - x1, 7.0); // 7-day gap is 7x wider than 1-day gap

      await pumpAtScale(
        tester,
        Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: WeightTrendChart(
              points: [
                for (final p in points)
                  WeightChartDatum(
                    date: p.date,
                    weightKg: p.weightKg,
                    trendKg: p.trendKg,
                  ),
              ],
              targetWeightKg: 78.0,
              showTargetLine: true,
              semanticLabel: 'Weight trend chart test',
            ),
          ),
        ),
        width: 390,
        height: 500,
      );
      await tester.pumpAndSettle();
      expectNoOverflow(tester);

      final targetFinder = find.byKey(const Key('weight-chart-target-label'));
      expect(targetFinder, findsOneWidget);
      final chartBox = tester.renderObject<RenderBox>(
        find.byKey(const Key('weight-chart-plot')),
      );
      final targetBox = tester.renderObject<RenderBox>(targetFinder);
      final latestBox = tester.renderObject<RenderBox>(
        find.byKey(const Key('weight-chart-latest-label')),
      );
      // Target 78 kg is below latest trend 82.9 kg -> target label has larger y.
      expect(
        targetBox.localToGlobal(Offset.zero).dy,
        greaterThan(latestBox.localToGlobal(Offset.zero).dy),
      );
      expect(
        targetBox.localToGlobal(Offset.zero).dy,
        lessThan(chartBox.localToGlobal(Offset(0, chartBox.size.height)).dy),
      );
    },
  );

  testWidgets(
    'FAB never covers the last weigh-in row when scrolled to bottom',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        weightTrendOverride: _loadedTrend(),
      );
      final backend = FakeBackend([user]);
      final container = _makeContainer(backend);
      addTearDown(container.dispose);

      await pumpAtScale(
        tester,
        const ProgressScreen(),
        width: 390,
        height: 844,
        textScale: 1.0,
        container: container,
      );
      await tester.pumpAndSettle();

      final listScroll = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(
        find.text('Thu 24 Sep'),
        300,
        scrollable: listScroll,
      );
      // Scroll fully to the end so bottom clearance padding is applied.
      await tester.drag(listScroll, const Offset(0, -600));
      await tester.pumpAndSettle();

      final lastRowBox = tester.renderObject<RenderBox>(
        find.text('Thu 24 Sep'),
      );
      final fabBox = tester.renderObject<RenderBox>(
        find.byType(FloatingActionButton),
      );
      expect(
        lastRowBox.localToGlobal(Offset(0, lastRowBox.size.height)).dy,
        lessThanOrEqualTo(fabBox.localToGlobal(Offset.zero).dy),
      );
    },
  );
}
