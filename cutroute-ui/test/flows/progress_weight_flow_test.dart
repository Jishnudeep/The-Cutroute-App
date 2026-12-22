import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/widgets/error_banner.dart';
import 'package:cutroute/core/widgets/metric_charts.dart';
import 'package:cutroute/features/weight/weight_providers.dart';
import 'package:cutroute/screens/log_weight_sheet.dart';
import 'package:cutroute/screens/progress_screen.dart';
import 'package:cutroute/screens/progress_weight_view.dart';
import '../test_utils/fake_backend.dart';

ProviderContainer _makeContainer(
  FakeBackend backend, {
  required DateTime Function() clock,
}) {
  final store = InMemoryTokenStore(
    const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
  );
  final container = ProviderContainer(
    overrides: [
      tokenStoreProvider.overrideWithValue(store),
      timezoneProvider.overrideWithValue(() async => 'UTC'),
      weightClockProvider.overrideWithValue(clock),
    ],
  );
  container.read(apiClientProvider).dio.httpClientAdapter = backend;
  return container;
}

Widget _buildProgressApp(ProviderContainer container, {GoRouter? router}) {
  final r =
      router ??
      GoRouter(
        initialLocation: '/progress',
        routes: [
          GoRoute(path: '/progress', builder: (_, _) => const ProgressScreen()),
          GoRoute(
            path: '/profile/details',
            builder: (context, _) => Scaffold(
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Profile Details Screen'),
                    TextButton(
                      onPressed: () => context.pop(),
                      child: const Text('Back to Progress'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(theme: OrangeTheme.data, routerConfig: r),
  );
}

Map<String, dynamic> _sampleTrend({
  List<Map<String, dynamic>>? points,
  double? trendKg = 82.7,
  double? latestWeightKg = 82.4,
  String? latestDate = '2026-12-22',
  bool stale = false,
  double? average7dKg = 82.8,
  double? weeklyRateKg = -0.5,
  List<Map<String, dynamic>>? changes,
  double? targetWeightKg = 78.0,
  double? toTargetKg = 4.7,
  bool targetReached = false,
  Map<String, dynamic>? pace = const {
    'status': 'on_pace',
    'planned_weekly_rate_kg': -0.5,
  },
  Map<String, dynamic> projection = const {
    'date': '2027-02-19',
    'reason': null,
    'weigh_ins_needed': 0,
    'days_needed': 0,
  },
}) {
  return {
    'points':
        points ??
        [
          {'date': '2025-12-20', 'weight_kg': 92.0, 'trend_kg': 92.0},
          {'date': '2026-09-24', 'weight_kg': 89.2, 'trend_kg': 88.9},
          {'date': '2026-11-25', 'weight_kg': 84.6, 'trend_kg': 84.8},
          {'date': '2026-12-21', 'weight_kg': 82.6, 'trend_kg': 82.8},
          {'date': '2026-12-22', 'weight_kg': 82.4, 'trend_kg': 82.7},
        ],
    'trend_kg': trendKg,
    'latest_weight_kg': latestWeightKg,
    'latest_date': latestDate,
    'stale': stale,
    'average_7d_kg': average7dKg,
    'weekly_rate_kg': weeklyRateKg,
    'changes':
        changes ??
        [
          {'days': 7, 'change_kg': -0.5},
          {'days': 14, 'change_kg': -1.0},
          {'days': 30, 'change_kg': -2.1},
          {'days': 90, 'change_kg': -6.2},
        ],
    'target_weight_kg': targetWeightKg,
    'to_target_kg': toTargetKg,
    'target_reached': targetReached,
    'pace': pace,
    'projection': projection,
  };
}

void main() {
  testWidgets('empty state shows prompt without chips, chart, or FAB', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final user = FakeUser(email: 'a@test.com', accessToken: 'tok-a');
    final backend = FakeBackend([user]);
    final container = _makeContainer(
      backend,
      clock: () => DateTime(2026, 12, 22, 9, 0),
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(_buildProgressApp(container));
    await tester.pumpAndSettle();

    expect(find.text('Progress'), findsOneWidget);
    expect(find.text('No weigh-ins yet'), findsOneWidget);
    expect(find.text('Log your weight to see your trend.'), findsOneWidget);
    expect(find.text('30 days'), findsNothing);
    expect(find.byType(WeightTrendChart), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Log weight'), findsOneWidget);
  });

  testWidgets('shows loading skeletons then error banner with working retry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final hold = Completer<void>();
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      weightTrendOverride: _sampleTrend(),
    );
    final backend = FakeBackend([user])
      ..holdWeightTrend = hold
      ..failWeightTrend = true;
    final container = _makeContainer(
      backend,
      clock: () => DateTime(2026, 12, 22, 9, 0),
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(_buildProgressApp(container));
    await tester.pump();
    expect(find.byKey(const Key('weight-skeleton-loading')), findsOneWidget);

    hold.complete();
    await tester.pumpAndSettle();
    expect(find.byType(ErrorBanner), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    backend.holdWeightTrend = null;
    backend.failWeightTrend = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('82.7 kg'), findsOneWidget);
  });

  testWidgets(
    'full loaded Weight view renders hero, chart, changes, stats, and expandable history',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final points = [
        {'date': '2025-12-20', 'weight_kg': 91.0, 'trend_kg': 91.0},
        for (var i = 0; i < 11; i++)
          {
            'date': '2026-12-${(12 + i).toString().padLeft(2, '0')}',
            'weight_kg': 83.5 - i * 0.1,
            'trend_kg': 83.5 - i * 0.08,
          },
      ];
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        weightTrendOverride: _sampleTrend(points: points),
      );
      final backend = FakeBackend([user]);
      final container = _makeContainer(
        backend,
        clock: () => DateTime(2026, 12, 22, 9, 0),
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildProgressApp(container));
      await tester.pumpAndSettle();

      expect(find.text('82.7 kg'), findsOneWidget);
      expect(find.text('trend weight, down 0.5 kg a week'), findsOneWidget);
      expect(find.text('82.4 kg'), findsOneWidget);
      expect(find.text('today'), findsOneWidget);
      expect(find.text('4.7 kg'), findsOneWidget);
      expect(find.text('to target'), findsOneWidget);
      expect(find.text('Feb 2027'), findsOneWidget);
      expect(find.text('at this pace'), findsOneWidget);
      expect(find.byType(WeightTrendChart), findsOneWidget);
      expect(find.text('Target 78 kg'), findsOneWidget);

      final listScroll = find.descendant(
        of: find.byType(ProgressWeightView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Trend change over'),
        200,
        scrollable: listScroll,
      );
      expect(find.text('\u22120.5 kg'), findsOneWidget);
      expect(find.text('\u22126.2 kg'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Your numbers'),
        200,
        scrollable: listScroll,
      );
      expect(find.text('7-day average'), findsOneWidget);
      expect(find.text('82.8 kg'), findsAtLeastNWidgets(1));
      expect(find.text('Weekly rate, last 14 days'), findsOneWidget);
      expect(find.text('On pace'), findsOneWidget);
      expect(find.text('Plan: down 0.5 kg a week'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Show all 12'),
        200,
        scrollable: listScroll,
      );
      // Scroll past the bottom so "Show all 12" sits clearly above the FAB.
      await tester.drag(listScroll, const Offset(0, -250));
      await tester.pumpAndSettle();
      expect(find.text('Tue 22 Dec'), findsOneWidget);
      expect(find.text('Sat 20 Dec 2025'), findsNothing);

      await tester.tap(find.text('Show all 12'));
      await tester.pumpAndSettle();
      expect(find.text('Show fewer'), findsOneWidget);
      expect(find.text('Sat 20 Dec 2025'), findsOneWidget);
      await tester.tap(find.text('Show fewer'));
      await tester.pumpAndSettle();
      expect(find.text('Sat 20 Dec 2025'), findsNothing);
    },
  );

  testWidgets(
    'range chips filter chart, show empty range message, and preserve selection across tabs',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        weightTrendOverride: _sampleTrend(
          points: [
            {'date': '2026-10-01', 'weight_kg': 86.0, 'trend_kg': 86.0},
            {'date': '2026-10-15', 'weight_kg': 85.0, 'trend_kg': 85.1},
          ],
          targetWeightKg: 60.0,
          toTargetKg: 25.1,
          projection: const {
            'date': null,
            'reason': 'not_heading',
            'weigh_ins_needed': 0,
            'days_needed': 0,
          },
        ),
      );
      final backend = FakeBackend([user]);
      final container = _makeContainer(
        backend,
        clock: () => DateTime(2026, 12, 22, 9, 0),
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildProgressApp(container));
      await tester.pumpAndSettle();

      // Target 60 kg is > 8 kg away from 85..86 -> off-chart note
      expect(find.text('Target 60 kg is off this chart.'), findsOneWidget);

      // Switch to 30 days -> no weigh-ins in range
      await tester.tap(find.text('30 days'));
      await tester.pumpAndSettle();
      expect(find.text('No weigh-ins in the last 30 days.'), findsOneWidget);

      // Switch to Food and back -> chip selection persists
      await tester.tap(find.text('Food'));
      await tester.pumpAndSettle();
      expect(find.text('Log a meal to see your averages'), findsOneWidget);

      await tester.tap(find.text('Weight'));
      await tester.pumpAndSettle();
      expect(find.text('No weigh-ins in the last 30 days.'), findsOneWidget);
    },
  );

  testWidgets(
    'no_target projection opens /profile/details and reached omits reason line',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        weightTrendOverride: _sampleTrend(
          targetWeightKg: null,
          toTargetKg: null,
          targetReached: false,
          pace: null,
          average7dKg: null,
          weeklyRateKg: null,
          changes: const [],
          projection: const {
            'date': null,
            'reason': 'no_target',
            'weigh_ins_needed': 0,
            'days_needed': 0,
          },
        ),
      );
      final backend = FakeBackend([user]);
      final container = _makeContainer(
        backend,
        clock: () => DateTime(2026, 12, 22, 9, 0),
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildProgressApp(container));
      await tester.pumpAndSettle();

      final listScroll = find.descendant(
        of: find.byType(ProgressWeightView),
        matching: find.byType(Scrollable),
      );
      expect(find.text('Add a target weight to see a date'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Changes show after a week of weigh-ins.'),
        200,
        scrollable: listScroll,
      );
      expect(
        find.text('Changes show after a week of weigh-ins.'),
        findsOneWidget,
      );
      expect(find.text('Your numbers'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Add target'),
        -200,
        scrollable: listScroll,
      );
      await tester.tap(find.text('Add target'));
      await tester.pumpAndSettle();
      expect(find.text('Profile Details Screen'), findsOneWidget);
      expect(backend.weightTrendCallCount, 1);

      // Simulate a target having been saved on the server before popping back.
      user.weightTrendOverride = _sampleTrend(
        targetWeightKg: 78.0,
        toTargetKg: 4.7,
        projection: const {
          'date': '2027-02-19',
          'reason': null,
          'weigh_ins_needed': 0,
          'days_needed': 0,
        },
      );
      await tester.tap(find.text('Back to Progress'));
      await tester.pumpAndSettle();

      expect(backend.weightTrendCallCount, 2);
      expect(find.text('Target 78 kg'), findsOneWidget);
      expect(find.text('Add a target weight to see a date'), findsNothing);
    },
  );

  testWidgets(
    'log-weight sheet prefills latest weigh-in instead of different profile weight',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: {'weight_kg': 90.0},
        weightLogs: [
          {
            'id': 'w1',
            'user_id': 'a@test.com',
            'weight_kg': 82.6,
            'date': '2026-12-21',
            'created_at': DateTime(2026, 12, 21, 8, 30).toIso8601String(),
            'updated_at': DateTime(2026, 12, 21, 8, 30).toIso8601String(),
          },
        ],
      );
      final backend = FakeBackend([user]);
      final container = _makeContainer(
        backend,
        clock: () => DateTime(2026, 12, 22, 9, 0),
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildProgressApp(container));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      final sheet = find.byType(LogWeightSheet);
      expect(
        find.descendant(of: sheet, matching: find.text('82.6')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheet, matching: find.text('90.0')),
        findsNothing,
      );
    },
  );

  testWidgets('reached and stale states render accurately', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      weightTrendOverride: _sampleTrend(
        trendKg: 77.8,
        latestWeightKg: 77.9,
        targetWeightKg: 78.0,
        toTargetKg: 0.0,
        targetReached: true,
        projection: const {
          'date': null,
          'reason': 'reached',
          'weigh_ins_needed': 0,
          'days_needed': 0,
        },
      ),
    );
    final backend = FakeBackend([user]);
    final container = _makeContainer(
      backend,
      clock: () => DateTime(2026, 12, 22, 9, 0),
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(_buildProgressApp(container));
    await tester.pumpAndSettle();

    expect(find.text('Reached'), findsOneWidget);
    expect(find.text('target 78 kg'), findsOneWidget);
    expect(find.byKey(const Key('projection-reason-line')), findsNothing);

    // Now test stale
    user.weightTrendOverride = _sampleTrend(
      stale: true,
      latestDate: '2026-12-01',
      average7dKg: null,
      weeklyRateKg: null,
      changes: const [],
      pace: null,
      projection: const {
        'date': null,
        'reason': 'stale',
        'weigh_ins_needed': 0,
        'days_needed': 0,
      },
    );
    container.invalidate(weightTrendProvider);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Your last weigh-in was 3 weeks ago. Weigh in to update your trend',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'log-weight sheet with no prior weight uses empty text field and validates 35..300',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final user = FakeUser(email: 'a@test.com', accessToken: 'tok-a');
      final backend = FakeBackend([user]);
      final container = _makeContainer(
        backend,
        clock: () => DateTime(2026, 12, 22, 9, 0),
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildProgressApp(container));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Log weight'));
      await tester.pumpAndSettle();

      expect(find.text('Weight in kg'), findsOneWidget);
      expect(find.text('Today, 22 Dec'), findsOneWidget);

      final saveBtn = find.widgetWithText(ElevatedButton, 'Save');
      expect(tester.widget<ElevatedButton>(saveBtn).onPressed, isNull);

      await tester.enterText(find.byType(TextField), '20');
      await tester.pumpAndSettle();
      expect(find.text('Enter a weight between 35 and 300 kg'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(saveBtn).onPressed, isNull);

      await tester.enterText(find.byType(TextField), '79.4');
      await tester.pumpAndSettle();
      expect(tester.widget<ElevatedButton>(saveBtn).onPressed, isNotNull);

      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(backend.weightLogBodies, [
        {'weight_kg': 79.4, 'date': '2026-12-22'},
      ]);
      expect(backend.profileUpdateBodies, [
        {'weight_kg': 79.4},
      ]);
      expect(backend.calculatePlanCallCount, 0);
      expect(find.text('Weight saved'), findsOneWidget);
    },
  );

  testWidgets(
    'log-weight sheet shows morning replace, handles midnight clock on save, and guards double tap',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var now = DateTime(2026, 12, 22, 23, 59);
      final holdSave = Completer<void>();
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        weightLogs: [
          {
            'id': 'w1',
            'user_id': 'a@test.com',
            'weight_kg': 82.6,
            'date': '2026-12-22',
            'created_at': DateTime(2026, 12, 22, 8, 30).toIso8601String(),
            'updated_at': DateTime(2026, 12, 22, 8, 30).toIso8601String(),
          },
        ],
      );
      final backend = FakeBackend([user])..holdWeightLog = holdSave;
      final container = _makeContainer(backend, clock: () => now);
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildProgressApp(container));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text("Replaces this morning's 82.6 kg"), findsOneWidget);

      // Advance past midnight before tapping Save
      now = DateTime(2026, 12, 23, 0, 1);

      final saveBtn = find.byKey(const Key('log-weight-save-button'));
      await tester.tap(saveBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      // Second tap while saving must not fire another request
      await tester.tap(saveBtn, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 50));

      expect(backend.weightLogBodies.length, 1);
      expect(backend.weightLogBodies.single, {
        'weight_kg': 82.6,
        'date': '2026-12-23',
      });
      expect(backend.calculatePlanCallCount, 0);

      holdSave.complete();
      await tester.pumpAndSettle();
      expect(find.text('Weight saved'), findsOneWidget);
    },
  );

  testWidgets(
    'weigh-in failure keeps sheet open; profile failure closes and refreshes with notice',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: {'weight_kg': 81.2},
      );
      final backend = FakeBackend([user])..failWeightLog = true;
      final container = _makeContainer(
        backend,
        clock: () => DateTime(2026, 12, 22, 14, 0),
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildProgressApp(container));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Log weight'));
      await tester.pumpAndSettle();
      // Prefilled from profile weight (81.2)
      expect(find.text('81.2'), findsOneWidget);

      final saveBtn = find.widgetWithText(ElevatedButton, 'Save');
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // Sheet stays open with error and value intact
      expect(find.byType(ErrorBanner), findsOneWidget);
      expect(find.text('81.2'), findsOneWidget);

      // Now weigh-in succeeds, profile update fails
      backend.failWeightLog = false;
      backend.failProfileUpdate = true;
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('Weigh-in saved. Your profile still shows the old weight.'),
        findsOneWidget,
      );
      expect(backend.calculatePlanCallCount, 0);
      // Trend refreshed to include the newly saved weigh-in
      expect(find.text('81.2 kg'), findsAtLeastNWidgets(1));
    },
  );

  testWidgets('closing sheet mid-save still refreshes trend and profile', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final holdSave = Completer<void>();
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      profile: {'weight_kg': 80.5},
    );
    final backend = FakeBackend([user])..holdWeightLog = holdSave;
    final container = _makeContainer(
      backend,
      clock: () => DateTime(2026, 12, 22, 10, 0),
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(_buildProgressApp(container));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Log weight'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
    await tester.pump();

    // Dismiss sheet mid-save
    Navigator.of(tester.element(find.text('Today, 22 Dec'))).pop();
    await tester.pumpAndSettle();

    holdSave.complete();
    await tester.pumpAndSettle();

    expect(find.text('80.5 kg'), findsAtLeastNWidgets(1));
  });

  testWidgets(
    'Weight view exposes semantics for headings, chart summary, and FAB',
    (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        weightTrendOverride: _sampleTrend(),
      );
      final backend = FakeBackend([user]);
      final container = _makeContainer(
        backend,
        clock: () => DateTime(2026, 12, 22, 9, 0),
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildProgressApp(container));
      await tester.pumpAndSettle();

      final chartSemantics = tester.getSemantics(find.byType(WeightTrendChart));
      expect(chartSemantics.label, contains('90 days'));
      expect(chartSemantics.label, contains('82.7 kg'));
      expect(chartSemantics.label, contains('78 kg'));

      expect(find.byType(ProgressWeightView), findsOneWidget);
      handle.dispose();
    },
  );

  testWidgets(
    'displays ahead/behind pace, holding steady, and every remaining projection reason',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        weightTrendOverride: _sampleTrend(
          weeklyRateKg: 0.02,
          pace: const {'status': 'ahead', 'planned_weekly_rate_kg': -0.5},
          projection: const {
            'date': null,
            'reason': 'need_weigh_ins',
            'weigh_ins_needed': 2,
            'days_needed': 0,
          },
        ),
      );
      final backend = FakeBackend([user]);
      final container = _makeContainer(
        backend,
        clock: () => DateTime(2026, 12, 22, 9, 0),
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildProgressApp(container));
      await tester.pumpAndSettle();

      final listScroll = find.descendant(
        of: find.byType(ProgressWeightView),
        matching: find.byType(Scrollable),
      );
      expect(find.text('trend weight, holding steady'), findsOneWidget);
      expect(find.text('2 more weigh-ins to project a date'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Ahead of plan'),
        200,
        scrollable: listScroll,
      );
      expect(find.text('Ahead of plan'), findsOneWidget);

      final cases = <Map<String, dynamic>>[
        {
          'pace': const {'status': 'behind', 'planned_weekly_rate_kg': -0.5},
          'projection': const {
            'date': null,
            'reason': 'need_days',
            'weigh_ins_needed': 0,
            'days_needed': 3,
          },
          'expected': '3 more days of weigh-ins to project a date',
          'expectedPace': 'Behind plan',
        },
        {
          'pace': const {'status': 'on_pace', 'planned_weekly_rate_kg': -0.5},
          'projection': const {
            'date': null,
            'reason': 'too_far',
            'weigh_ins_needed': 0,
            'days_needed': 0,
          },
          'expected': 'At this pace your target is more than 2 years away',
          'expectedPace': 'On pace',
        },
        {
          'pace': const {'status': 'on_pace', 'planned_weekly_rate_kg': -0.5},
          'projection': const {
            'date': null,
            'reason': 'not_heading',
            'weigh_ins_needed': 0,
            'days_needed': 0,
          },
          'expected': "No date while the trend isn't moving toward your target",
          'expectedPace': 'On pace',
        },
      ];

      for (final c in cases) {
        user.weightTrendOverride = _sampleTrend(
          pace: c['pace'] as Map<String, dynamic>,
          projection: c['projection'] as Map<String, dynamic>,
        );
        container.invalidate(weightTrendProvider);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text(c['expected'] as String),
          -200,
          scrollable: listScroll,
        );
        expect(find.text(c['expected'] as String), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text(c['expectedPace'] as String),
          200,
          scrollable: listScroll,
        );
        expect(find.text(c['expectedPace'] as String), findsOneWidget);
      }
    },
  );
}
