import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/features/lifts/lift_providers.dart';
import 'package:cutroute/screens/progress_screen.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../test_utils/fake_backend.dart';

Future<void> _pumpProgressOnLifts(
  WidgetTester tester,
  FakeBackend backend, {
  required DateTime clock,
  Size size = const Size(390, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  final store = InMemoryTokenStore(
    const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
  );
  final container = ProviderContainer(
    overrides: [
      tokenStoreProvider.overrideWithValue(store),
      timezoneProvider.overrideWithValue(() async => 'UTC'),
      liftsClockProvider.overrideWithValue(() => clock),
    ],
  );
  addTearDown(container.dispose);
  container.read(apiClientProvider).dio.httpClientAdapter = backend;

  final router = GoRouter(
    initialLocation: '/progress',
    routes: [
      GoRoute(path: '/progress', builder: (_, _) => const ProgressScreen()),
      GoRoute(
        path: '/workouts',
        builder: (ctx, _) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => ctx.pop(),
              child: const Text('Back from Workouts'),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/lifts/:exerciseId',
        builder: (ctx, state) => Scaffold(
          body: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Lift Detail ${state.pathParameters['exerciseId']} ${state.extra}',
              ),
              ElevatedButton(
                onPressed: () => ctx.pop(),
                child: const Text('Back to Lifts'),
              ),
            ],
          ),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();

  final liftsTab = find.text('Lifts');
  await tester.ensureVisible(liftsTab);
  await tester.pumpAndSettle();
  await tester.tap(liftsTab);
  await tester.pumpAndSettle();
}

void main() {
  final today = DateTime(2026, 12, 22, 14, 0);

  testWidgets(
    'renders lifts in server order, handles chips, bodyweight, sparkline day offsets, and reloads on return',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        liftsList: [
          {
            'exercise_id': 'ex-bench',
            'name': 'Bench press',
            'muscle_group': 'chest',
            'bodyweight': false,
            'points': [
              {
                'session_id': 's1',
                'local_date': '2026-10-13',
                'top_weight_kg': 70.0,
                'top_reps': 8,
              },
              {
                'session_id': 's2',
                'local_date': '2026-10-20',
                'top_weight_kg': 75.0,
                'top_reps': 8,
              },
              {
                'session_id': 's3',
                'local_date': '2026-12-22',
                'top_weight_kg': 80.0,
                'top_reps': 6,
              },
            ],
          },
          {
            'exercise_id': 'ex-pullup',
            'name': 'Pull-up',
            'muscle_group': 'lats',
            'bodyweight': true,
            'points': [
              {
                'session_id': 'p1',
                'local_date': '2026-11-10',
                'top_weight_kg': 0.0,
                'top_reps': 9,
              },
              {
                'session_id': 'p2',
                'local_date': '2026-12-22',
                'top_weight_kg': 0.0,
                'top_reps': 12,
              },
            ],
          },
          {
            'exercise_id': 'ex-old',
            'name': 'Dip',
            'muscle_group': 'chest',
            'bodyweight': false,
            'points': [
              {
                'session_id': 'd1',
                'local_date': '2026-10-01',
                'top_weight_kg': 20.0,
                'top_reps': 8,
              },
            ],
          },
        ],
      );
      final backend = FakeBackend([user])..serverTodayOverride = today;

      await _pumpProgressOnLifts(tester, backend, clock: today);

      // One fetch of /api/exercises/lifts.
      expect(backend.liftsListCallCount, 1);
      expect(find.text('Heaviest weight, latest session'), findsOneWidget);
      expect(find.text('Bench press'), findsOneWidget);
      expect(find.text('up 10 kg in 10 weeks'), findsOneWidget);
      expect(find.text('80 kg'), findsOneWidget);
      expect(find.text('Pull-up'), findsOneWidget);
      expect(find.text('up 3 reps in 6 weeks'), findsOneWidget);
      expect(find.text('12 reps'), findsOneWidget);
      expect(find.text('Dip'), findsOneWidget);
      expect(find.text('1 session in these 12 weeks'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Bench press, 80 kg, up 10 kg in 10 weeks'),
        findsOneWidget,
      );

      // Sparkline plots points by calendar day offsets, not list index.
      final benchSparkline = tester
          .widgetList<LineChart>(find.byType(LineChart))
          .first;
      final spots = benchSparkline.data.lineBarsData.single.spots;
      expect(spots.map((s) => s.x).toList(), [0.0, 7.0, 70.0]);

      // Switching to 4 weeks filters locally and keeps 1 fetch.
      await tester.tap(find.byKey(const Key('lifts-range-4w')));
      await tester.pumpAndSettle();
      expect(find.text('Not done in these 4 weeks'), findsOneWidget);
      expect(backend.liftsListCallCount, 1);

      // Tapping a row opens /lifts/:id and returning reloads while keeping chip.
      await tester.tap(find.byKey(const Key('lift-row-ex-bench')));
      await tester.pumpAndSettle();
      expect(find.text('Lift Detail ex-bench Bench press'), findsOneWidget);
      await tester.tap(find.text('Back to Lifts'));
      await tester.pumpAndSettle();

      expect(backend.liftsListCallCount, 2);
      // 4 weeks chip stays selected.
      expect(find.text('Not done in these 4 weeks'), findsOneWidget);
    },
  );

  testWidgets('lifts keeps scroll position after returning from lift detail', (
    tester,
  ) async {
    final manyLifts = [
      for (var i = 0; i < 20; i++)
        {
          'exercise_id': 'ex-$i',
          'name': 'Exercise $i',
          'muscle_group': 'chest',
          'bodyweight': false,
          'points': [
            {
              'session_id': 's-$i',
              'local_date': '2026-12-20',
              'top_weight_kg': 50.0 + i,
              'top_reps': 8,
            },
          ],
        },
    ];
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      liftsList: manyLifts,
    );
    final backend = FakeBackend([user])..serverTodayOverride = today;

    await _pumpProgressOnLifts(
      tester,
      backend,
      clock: today,
      size: const Size(390, 640),
    );

    final lastRow = find.byKey(const Key('lift-row-ex-19'));
    await tester.scrollUntilVisible(
      lastRow,
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(lastRow, findsOneWidget);

    await tester.tap(lastRow);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back to Lifts'));
    await tester.pumpAndSettle();

    expect(backend.liftsListCallCount, 2);
    expect(lastRow, findsOneWidget);
  });

  testWidgets('empty lifts state shows button to Workouts', (tester) async {
    final user = FakeUser(email: 'a@test.com', accessToken: 'tok-a');
    final backend = FakeBackend([user])..serverTodayOverride = today;

    await _pumpProgressOnLifts(tester, backend, clock: today);

    expect(find.text('Log a workout to see your lifts'), findsOneWidget);
    expect(find.text('Go to Workouts'), findsOneWidget);
    await tester.tap(find.text('Go to Workouts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back from Workouts'));
    await tester.pumpAndSettle();
    expect(backend.liftsListCallCount, 2);
  });

  testWidgets('lifts error state retries cleanly', (tester) async {
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      liftsList: [
        {
          'exercise_id': 'ex-bench',
          'name': 'Bench press',
          'muscle_group': 'chest',
          'bodyweight': false,
          'points': [
            {
              'session_id': 's1',
              'local_date': '2026-12-20',
              'top_weight_kg': 80.0,
              'top_reps': 8,
            },
          ],
        },
      ],
    );
    final backend = FakeBackend([user])
      ..serverTodayOverride = today
      ..failLiftsList = true;

    await _pumpProgressOnLifts(tester, backend, clock: today);

    expect(find.text('Try again'), findsOneWidget);
    backend.failLiftsList = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Bench press'), findsOneWidget);
  });
}
