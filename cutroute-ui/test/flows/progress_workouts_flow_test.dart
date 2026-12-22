import 'dart:async';

import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/widgets/metric_charts.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/screens/progress_screen.dart';
import 'package:cutroute/screens/progress_workouts_view.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../test_utils/fake_backend.dart';

List<Map<String, dynamic>> _make52Weeks({
  required DateTime today,
  double lastFullVol = 33500,
  double prevVol = 31900,
  int lastFullSessions = 4,
  int prevSessions = 4,
  int lastFullSets = 79,
  int lastFullMinutes = 250,
}) {
  final monday = DateTime(
    today.year,
    today.month,
    today.day - (today.weekday - DateTime.monday),
  );
  return [
    for (var i = 51; i >= 0; i--)
      () {
        final ws = DateTime(monday.year, monday.month, monday.day - 7 * i);
        final wire =
            '${ws.year.toString().padLeft(4, '0')}-${ws.month.toString().padLeft(2, '0')}-${ws.day.toString().padLeft(2, '0')}';
        if (i == 0) {
          return {
            'week_start': wire,
            'volume_kg': 8000.0,
            'sets': 20,
            'minutes': 60,
            'sessions': 1,
          };
        }
        if (i == 1) {
          return {
            'week_start': wire,
            'volume_kg': lastFullVol,
            'sets': lastFullSets,
            'minutes': lastFullMinutes,
            'sessions': lastFullSessions,
          };
        }
        if (i == 2) {
          return {
            'week_start': wire,
            'volume_kg': prevVol,
            'sets': 70,
            'minutes': 230,
            'sessions': prevSessions,
          };
        }
        return {
          'week_start': wire,
          'volume_kg': 25000.0,
          'sets': 65,
          'minutes': 200,
          'sessions': 3,
        };
      }(),
  ];
}

Future<ProviderContainer> _pumpProgressOnWorkouts(
  WidgetTester tester,
  FakeBackend backend, {
  required DateTime clock,
  GoRouter? routerOverride,
}) async {
  tester.view.physicalSize = const Size(390, 2200);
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
      workoutsClockProvider.overrideWithValue(() => clock),
    ],
  );
  addTearDown(container.dispose);
  container.read(apiClientProvider).dio.httpClientAdapter = backend;

  final router =
      routerOverride ??
      GoRouter(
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
            path: '/workout/:id',
            builder: (ctx, state) => Scaffold(
              body: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Workout Detail ${state.pathParameters['id']}'),
                  ElevatedButton(
                    onPressed: () => ctx.pop(),
                    child: const Text('Back to Progress'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
  if (routerOverride == null) {
    addTearDown(router.dispose);
  }

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();

  final workoutsTab = find.descendant(
    of: find.byType(SegmentedButton<ProgressTab>),
    matching: find.text('Workouts'),
  );
  await tester.ensureVisible(workoutsTab);
  await tester.pumpAndSettle();
  await tester.tap(workoutsTab);
  await tester.pumpAndSettle();
  expect(find.byType(ProgressWorkoutsView), findsOneWidget);
  return container;
}

void main() {
  final today = DateTime(2026, 12, 22, 14, 0); // Tuesday

  testWidgets(
    'full Workouts view renders hero, weekly totals, muscles, grid, and steps/cardio',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        profile: {'step_goal': 10000},
        workoutStatsOverride: {
          'weeks': _make52Weeks(today: today),
          'last_7_days': {
            'volume_kg': 33500.0,
            'sets': 79,
            'minutes': 250,
            'sessions': 4,
          },
          'muscles': [
            {'muscle_group': 'quads', 'sets_7d': 14, 'avg_sets_4w': 13.5},
            {'muscle_group': 'rear_delts', 'sets_7d': 6, 'avg_sets_4w': 8.0},
          ],
          'first_workout_date': '2025-11-10',
        },
        workoutSessions: [
          {
            'id': 'w-dec-1',
            'routine_name': 'Legs A',
            'start_time': '2026-12-01T10:00:00Z',
            'end_time': '2026-12-01T11:00:00Z',
            'status': 'completed',
            'local_date': '2026-12-01',
            'duration_minutes': 60,
            'sets': const <Map<String, dynamic>>[],
          },
        ],
        steps: [
          {
            'id': 's1',
            'user_id': 'a@test.com',
            'step_count': 8700,
            'date': '2026-12-15',
            'created_at': '2026-12-15T20:00:00Z',
            'updated_at': '2026-12-15T20:00:00Z',
          },
        ],
        cardioSessions: [
          {
            'id': 'c1',
            'user_id': 'a@test.com',
            'activity_type': 'running',
            'intensity': 'moderate',
            'duration_minutes': 90,
            'date': '2026-12-16',
            'created_at': '2026-12-16T20:00:00Z',
            'updated_at': '2026-12-16T20:00:00Z',
          },
        ],
      );
      final backend = FakeBackend([user])..serverTodayOverride = today;

      await _pumpProgressOnWorkouts(tester, backend, clock: today);

      // Single stats?weeks=52 fetch.
      expect(backend.workoutStatsWeeksQueries, [52]);

      // Hero block.
      expect(find.text('33,500 kg'), findsOneWidget);
      expect(
        find.text('lifted last week, up 5% on the week before'),
        findsOneWidget,
      );
      expect(find.text('4 h 10 min'), findsOneWidget);

      // Weekly totals mode switching.
      expect(
        find.text('Volume is weight × reps, added up over every set, in kg.'),
        findsOneWidget,
      );
      expect(find.text('This week'), findsWidgets);
      final weeklyCard = find.byKey(const Key('workouts-weekly-totals-card'));
      final weeklyAvgFinder = find.descendant(
        of: weeklyCard,
        matching: find.textContaining('average '),
      );
      expect(weeklyAvgFinder, findsWidgets);
      // Average label is outside MetricBarChart (legend row between chips & chart).
      expect(
        find.descendant(
          of: find.descendant(
            of: weeklyCard,
            matching: find.byType(MetricBarChart),
          ),
          matching: find.textContaining('average '),
        ),
        findsNothing,
      );
      final volumeChipRect = tester.getRect(
        find.byKey(const Key('workouts-mode-volume')),
      );
      final weeklyAvgRect = tester.getRect(
        find.descendant(of: weeklyCard, matching: find.text('average 26.4K')),
      );
      final weeklyChartRect = tester.getRect(
        find.descendant(of: weeklyCard, matching: find.byType(MetricBarChart)),
      );
      expect(
        weeklyAvgRect.top - volumeChipRect.bottom,
        greaterThanOrEqualTo(12.0),
      );
      expect(weeklyChartRect.top, greaterThan(weeklyAvgRect.bottom));

      await tester.tap(find.byKey(const Key('workouts-mode-sets')));
      await tester.pumpAndSettle();
      expect(find.text('Completed sets logged each week.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('workouts-mode-time')));
      await tester.pumpAndSettle();
      expect(find.text('Total time spent training each week.'), findsOneWidget);
      // Time axis is plotted in hours (0, 2 h, 4 h), not metres ("300m").
      final timeChart = find.descendant(
        of: weeklyCard,
        matching: find.byType(MetricBarChart),
      );
      expect(
        find.descendant(of: timeChart, matching: find.text('0')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: timeChart, matching: find.text('2 h')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: timeChart, matching: find.text('4 h')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: timeChart, matching: find.textContaining('m')),
        findsOneWidget, // Only the highlighted bar label "4 h 10 min".
      );
      expect(
        find.descendant(of: timeChart, matching: find.text('4 h 10 min')),
        findsOneWidget,
      );

      // Range chips slice locally without re-fetching stats.
      await tester.tap(find.byKey(const Key('workouts-range-4w')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('workouts-range-1y')));
      await tester.pumpAndSettle();
      expect(backend.workoutStatsCallCount, 1);

      // Muscles card + semantics.
      expect(find.text('your usual week (4-week average)'), findsOneWidget);
      expect(find.text('Quads'), findsOneWidget);
      expect(find.text('Rear delts'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Quads, 14 sets, usually 13.5'),
        findsOneWidget,
      );

      // Steps & Cardio card + goal legend outside plot + mode switch.
      final stepsCard = find.byKey(const Key('workouts-steps-cardio-card'));
      expect(
        find.text('Average steps a day. Last week: 8,700.'),
        findsOneWidget,
      );
      expect(
        find.descendant(of: stepsCard, matching: find.text('goal 10,000')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.descendant(
            of: stepsCard,
            matching: find.byType(MetricBarChart),
          ),
          matching: find.text('goal 10,000'),
        ),
        findsNothing,
      );
      final stepsChipRect = tester.getRect(
        find.byKey(const Key('workouts-activity-steps')),
      );
      final goalRect = tester.getRect(find.text('goal 10,000'));
      final stepsChartRect = tester.getRect(
        find.descendant(of: stepsCard, matching: find.byType(MetricBarChart)),
      );
      expect(goalRect.top - stepsChipRect.bottom, greaterThanOrEqualTo(12.0));
      expect(stepsChartRect.top, greaterThan(goalRect.bottom));

      await tester.tap(find.byKey(const Key('workouts-activity-cardio')));
      await tester.pumpAndSettle();
      expect(find.text('Cardio minutes. Last week: 90.'), findsOneWidget);
      expect(find.text('goal 10,000'), findsNothing);
      final cardioChipRect = tester.getRect(
        find.byKey(const Key('workouts-activity-cardio')),
      );
      final cardioChartRect = tester.getRect(
        find.descendant(of: stepsCard, matching: find.byType(MetricBarChart)),
      );
      expect(
        cardioChartRect.top - cardioChipRect.bottom,
        greaterThanOrEqualTo(12.0),
      );
    },
  );

  testWidgets('empty workouts hides cards 1-4 and keeps steps and cardio', (
    tester,
  ) async {
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      steps: [
        {
          'id': 's1',
          'user_id': 'a@test.com',
          'step_count': 7500,
          'date': '2026-12-15',
          'created_at': '2026-12-15T20:00:00Z',
          'updated_at': '2026-12-15T20:00:00Z',
        },
      ],
    );
    final backend = FakeBackend([user])..serverTodayOverride = today;

    await _pumpProgressOnWorkouts(tester, backend, clock: today);

    expect(find.text('Log a workout to see your volume'), findsOneWidget);
    expect(find.text('Go to Workouts'), findsOneWidget);
    expect(find.byKey(const Key('workouts-weekly-totals-card')), findsNothing);
    expect(find.byKey(const Key('workouts-muscles-card')), findsNothing);
    expect(find.byKey(const Key('workouts-month-grid-card')), findsNothing);
    expect(find.byKey(const Key('workouts-steps-cardio-card')), findsOneWidget);
    expect(find.text('Average steps a day. Last week: 7,500.'), findsOneWidget);

    // Returning from Workouts reloads stats.
    await tester.tap(find.text('Go to Workouts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back from Workouts'));
    await tester.pumpAndSettle();
    expect(backend.workoutStatsCallCount, 2);
  });

  testWidgets(
    'no workouts last week shows empty hero, null avg hides muscle ticks',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        workoutStatsOverride: {
          'weeks': _make52Weeks(
            today: today,
            lastFullVol: 0,
            lastFullSessions: 0,
            lastFullSets: 0,
            lastFullMinutes: 0,
          ),
          'last_7_days': {
            'volume_kg': 0.0,
            'sets': 0,
            'minutes': 0,
            'sessions': 0,
          },
          'muscles': [
            {'muscle_group': 'chest', 'sets_7d': 5, 'avg_sets_4w': null},
          ],
          'first_workout_date': '2026-12-10',
        },
      );
      final backend = FakeBackend([user])..serverTodayOverride = today;

      await _pumpProgressOnWorkouts(tester, backend, clock: today);

      expect(find.text('No workouts last week'), findsOneWidget);
      expect(find.text('your usual week (4-week average)'), findsNothing);
      expect(
        find.text('Log steps or cardio to see them here.'),
        findsOneWidget,
      );
      // No step goal line when profile has no goal.
      expect(find.textContaining('Goal '), findsNothing);
    },
  );

  testWidgets(
    'month grid navigates across year, opens old month workout, handles 2 sessions & double tap, and reloads on return',
    (tester) async {
      final holdHistory = Completer<void>();
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        workoutStatsOverride: {
          'weeks': _make52Weeks(today: today),
          'last_7_days': {
            'volume_kg': 33500.0,
            'sets': 79,
            'minutes': 250,
            'sessions': 4,
          },
          'muscles': const <Map<String, dynamic>>[],
          'first_workout_date': '2025-11-05',
        },
        workoutSessions: [
          {
            'id': 'w-old-1',
            'routine_name': 'Old Pull',
            'start_time': '2025-11-12T10:00:00Z',
            'end_time': '2025-11-12T11:00:00Z',
            'status': 'completed',
            'local_date': '2025-11-12',
            'duration_minutes': 60,
            'sets': const <Map<String, dynamic>>[],
          },
          {
            'id': 'w-dec-a',
            'routine_name': 'Morning Upper',
            'start_time': '2026-12-03T08:00:00Z',
            'end_time': '2026-12-03T08:45:00Z',
            'status': 'completed',
            'local_date': '2026-12-03',
            'duration_minutes': 45,
            'sets': const <Map<String, dynamic>>[],
          },
          {
            'id': 'w-dec-b',
            'routine_name': 'Evening Lower',
            'start_time': '2026-12-03T18:00:00Z',
            'end_time': '2026-12-03T19:00:00Z',
            'status': 'completed',
            'local_date': '2026-12-03',
            'duration_minutes': 60,
            'sets': const <Map<String, dynamic>>[],
          },
        ],
      );
      final backend = FakeBackend([user])..serverTodayOverride = today;

      await _pumpProgressOnWorkouts(tester, backend, clock: today);

      // Next disabled on current month.
      final nextBtn = tester.widget<IconButton>(
        find.byKey(const Key('calendar-next-month')),
      );
      expect(nextBtn.onPressed, isNull);
      expect(find.text('December'), findsOneWidget);
      expect(find.text('No sets in the last 7 days.'), findsOneWidget);

      // Double tap on trained day 3 only issues one history request.
      backend.holdWorkoutHistory = holdHistory;
      final day3 = find.bySemanticsLabel('Thursday 3 December, trained');
      await tester.tap(day3);
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(day3);
      await tester.pump(const Duration(milliseconds: 20));
      expect(backend.workoutHistoryMonthQueries, ['2026-12']);
      holdHistory.complete();
      await tester.pumpAndSettle();
      backend.holdWorkoutHistory = null;

      // Two sessions open chooser sheet.
      expect(find.text('Which workout?'), findsOneWidget);
      expect(find.text('Morning Upper'), findsOneWidget);
      expect(find.text('Evening Lower'), findsOneWidget);
      await tester.tap(find.text('Evening Lower'));
      await tester.pumpAndSettle();
      expect(find.text('Workout Detail w-dec-b'), findsOneWidget);

      // Popping back reloads stats and calendar.
      final statsBeforePop = backend.workoutStatsCallCount;
      await tester.tap(find.text('Back to Progress'));
      await tester.pumpAndSettle();
      expect(backend.workoutStatsCallCount, statsBeforePop + 1);

      // Navigate back 13 months from Dec 2026 -> Nov 2025.
      for (var i = 0; i < 13; i++) {
        await tester.tap(find.byKey(const Key('calendar-prev-month')));
        await tester.pumpAndSettle();
      }
      expect(find.text('November 2025'), findsOneWidget);
      expect(find.text('Trained 1 day in November 2025.'), findsOneWidget);
      // Previous disabled on first_workout_date's month.
      final prevBtn = tester.widget<IconButton>(
        find.byKey(const Key('calendar-prev-month')),
      );
      expect(prevBtn.onPressed, isNull);

      // Opening old month workout uses month query.
      await tester.tap(find.bySemanticsLabel('Wednesday 12 November, trained'));
      await tester.pumpAndSettle();
      expect(backend.workoutHistoryMonthQueries.last, '2025-11');
      expect(find.text('Workout Detail w-old-1'), findsOneWidget);
    },
  );

  testWidgets(
    'calendar and steps/cardio errors fail independently with retry',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        workoutStatsOverride: {
          'weeks': _make52Weeks(today: today),
          'last_7_days': {
            'volume_kg': 33500.0,
            'sets': 79,
            'minutes': 250,
            'sessions': 4,
          },
          'muscles': const <Map<String, dynamic>>[],
          'first_workout_date': '2026-11-01',
        },
        steps: [
          {
            'id': 's1',
            'user_id': 'a@test.com',
            'step_count': 8000,
            'date': '2026-12-15',
            'created_at': '2026-12-15T20:00:00Z',
            'updated_at': '2026-12-15T20:00:00Z',
          },
        ],
      );
      final backend = FakeBackend([user])
        ..serverTodayOverride = today
        ..failWorkoutCalendar = true
        ..failStepsGet = true;

      await _pumpProgressOnWorkouts(tester, backend, clock: today);

      // Hero still renders while calendar and steps show their own errors.
      expect(find.text('33,500 kg'), findsOneWidget);
      expect(find.text('Try again'), findsNWidgets(2));

      backend.failWorkoutCalendar = false;
      backend.failStepsGet = false;
      await tester.tap(find.text('Try again').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Try again').last);
      await tester.pumpAndSettle();

      expect(find.text('Try again'), findsNothing);
      expect(
        find.text('Average steps a day. Last week: 8,000.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('step goal above all bars still expands the bar chart y scale', (
    tester,
  ) async {
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      profile: {'step_goal': 15000},
      workoutStatsOverride: {
        'weeks': _make52Weeks(today: today),
        'last_7_days': {
          'volume_kg': 33500.0,
          'sets': 79,
          'minutes': 250,
          'sessions': 4,
        },
        'muscles': const <Map<String, dynamic>>[],
        'first_workout_date': '2026-11-01',
      },
      steps: [
        {
          'id': 's1',
          'user_id': 'a@test.com',
          'step_count': 4000,
          'date': '2026-12-15',
          'created_at': '2026-12-15T20:00:00Z',
          'updated_at': '2026-12-15T20:00:00Z',
        },
      ],
    );
    final backend = FakeBackend([user])..serverTodayOverride = today;

    await _pumpProgressOnWorkouts(tester, backend, clock: today);

    final charts = tester.widgetList<BarChart>(find.byType(BarChart)).toList();
    expect(charts.length, 2);
    expect(charts[1].data.maxY, greaterThanOrEqualTo(15000));
  });

  testWidgets('uses app router route names for /progress', (tester) async {
    // Sanity check the exported appRoutes includes /progress.
    expect(appRoutes.any((r) => r is GoRoute && r.path == '/progress'), isTrue);
  });

  testWidgets(
    'Monday rollover shifts current week and month label with fixed clock',
    (tester) async {
      final monday = DateTime(2026, 12, 21, 0, 1); // Just past Sunday midnight
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        workoutStatsOverride: {
          'weeks': _make52Weeks(
            today: monday,
            lastFullVol: 15000,
            prevVol: 15000,
            lastFullSessions: 1,
            lastFullSets: 1,
            lastFullMinutes: 45,
          ),
          'last_7_days': {
            'volume_kg': 15000.0,
            'sets': 1,
            'minutes': 45,
            'sessions': 1,
          },
          'muscles': const <Map<String, dynamic>>[],
          'first_workout_date': '2026-12-01',
        },
      );
      final backend = FakeBackend([user])..serverTodayOverride = monday;

      await _pumpProgressOnWorkouts(tester, backend, clock: monday);

      expect(find.text('15,000 kg'), findsOneWidget);
      expect(
        find.text('lifted last week, the same as the week before'),
        findsOneWidget,
      );
      // Singular labels for 1 workout and 1 set.
      expect(find.text('workout'), findsOneWidget);
      expect(find.text('set'), findsOneWidget);
      expect(find.text('45 min'), findsOneWidget);
    },
  );
}
