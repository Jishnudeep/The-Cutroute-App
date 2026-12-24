import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/main.dart';
import '../test_utils/fake_backend.dart';

Map<String, dynamic> _session({
  required String id,
  String? routineName = 'Push Day A',
  String startTime = '2026-12-15T17:40:00',
  String? endTime = '2026-12-15T18:42:00',
  String status = 'completed',
  String localDate = '2026-12-15',
  int? durationMinutes = 62,
  int? effort = 8,
  String? effortLabel = 'Very Hard',
  String? privateNote = 'Left shoulder tight.',
  List<String> recordExerciseIds = const ['ex-bench'],
  List<Map<String, dynamic>>? sets,
}) => {
  'id': id,
  'routine_id': routineName == null ? null : 'rt-1',
  'routine_name': routineName,
  'start_time': startTime,
  'end_time': endTime,
  'status': status,
  'local_date': localDate,
  'duration_minutes': durationMinutes,
  'effort': effort,
  'effort_label': effortLabel,
  'private_note': privateNote,
  'record_exercise_ids': recordExerciseIds,
  'sets':
      sets ??
      [
        {
          'id': '$id-s1',
          'exercise_id': 'ex-bench',
          'exercise_name': 'Bench press',
          'set_number': 1,
          'reps': 8,
          'weight_kg': 80.0,
        },
        {
          'id': '$id-s2',
          'exercise_id': 'ex-bench',
          'exercise_name': 'Bench press',
          'set_number': 2,
          'reps': 8,
          'weight_kg': 80.0,
        },
      ],
};

Future<(ProviderContainer, InMemoryTokenStore)> _pumpApp(
  WidgetTester tester,
  FakeBackend backend, {
  required DateTime now,
}) async {
  tester.view.physicalSize = const Size(390, 844);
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
      workoutsClockProvider.overrideWithValue(() => now),
    ],
  );
  addTearDown(container.dispose);
  container.read(apiClientProvider).dio.httpClientAdapter = backend;

  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const CutRouteApp()),
  );
  await tester.pumpAndSettle();
  container.read(routerProvider).go('/workouts');
  await tester.pumpAndSettle();
  backend.workoutHistoryDaysQueries.clear();
  return (container, store);
}

void main() {
  final today = DateTime(2026, 12, 15, 19, 0);

  testWidgets('calendar tap with one workout opens past workout screen', (
    tester,
  ) async {
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      workoutSessions: [_session(id: 'w-1')],
    );
    final backend = FakeBackend([user]);
    await _pumpApp(tester, backend, now: today);

    expect(find.text('Tap a marked day to see that workout.'), findsOneWidget);
    await tester.tap(
      find.bySemanticsLabel('Tuesday 15 December, workout done'),
    );
    await tester.pumpAndSettle();

    expect(backend.workoutHistoryDaysQueries.last, 62);
    expect(find.text('Push Day A'), findsOneWidget);
    // Hero card total and the single exercise row both display 1,280 kg.
    expect(find.text('1,280 kg'), findsNWidgets(2));
    expect(find.text('lifted in this workout'), findsOneWidget);
    expect(find.text('62 min'), findsOneWidget);
    expect(find.text('8 of 10'), findsOneWidget);
    expect(find.text('effort, very hard'), findsOneWidget);
    expect(find.text('Best'), findsOneWidget);
    expect(find.text('Your note'), findsOneWidget);
    expect(find.text('Left shoulder tight.'), findsOneWidget);
  });

  testWidgets('calendar tap with two workouts opens picker newest last', (
    tester,
  ) async {
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      workoutSessions: [
        _session(
          id: 'w-pm',
          routineName: 'Evening Pull',
          startTime: '2026-12-15T18:00:00',
          endTime: '2026-12-15T18:45:00',
          durationMinutes: 45,
        ),
        _session(
          id: 'w-am',
          routineName: 'Morning Push',
          startTime: '2026-12-15T07:30:00',
          endTime: '2026-12-15T08:20:00',
          durationMinutes: 50,
        ),
      ],
    );
    final backend = FakeBackend([user]);
    await _pumpApp(tester, backend, now: today);

    await tester.tap(
      find.bySemanticsLabel('Tuesday 15 December, workout done'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Which workout?'), findsOneWidget);
    final amY = tester.getTopLeft(find.text('Morning Push')).dy;
    final pmY = tester.getTopLeft(find.text('Evening Pull')).dy;
    expect(amY, lessThan(pmY));

    await tester.tap(find.text('Evening Pull'));
    await tester.pumpAndSettle();
    expect(find.text('Evening Pull'), findsOneWidget);
  });

  testWidgets('calendar tap with zero sessions shows snackbar and reloads', (
    tester,
  ) async {
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      workoutCalendarDates: {'2026-12-15'},
      workoutSessions: [],
    );
    final backend = FakeBackend([user]);
    await _pumpApp(tester, backend, now: today);

    await tester.tap(
      find.bySemanticsLabel('Tuesday 15 December, workout done'),
    );
    await tester.pumpAndSettle();
    expect(find.text('That workout is no longer here.'), findsOneWidget);
  });

  testWidgets('calendar tap failure shows snackbar with Try again', (
    tester,
  ) async {
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      workoutSessions: [_session(id: 'w-1')],
    );
    final backend = FakeBackend([user])..failWorkoutHistory = true;
    await _pumpApp(tester, backend, now: today);

    await tester.tap(
      find.bySemanticsLabel('Tuesday 15 December, workout done'),
    );
    await tester.pumpAndSettle();
    expect(
      find.text("Couldn't open that day. Check your connection."),
      findsOneWidget,
    );

    backend.failWorkoutHistory = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Push Day A'), findsOneWidget);
  });

  testWidgets(
    'past workout covers no feedback, no note, bodyweight, empty, 404, retry',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        workoutSessions: [
          _session(
            id: 'w-plain',
            routineName: null,
            effort: null,
            effortLabel: null,
            privateNote: null,
            recordExerciseIds: const [],
          ),
          _session(
            id: 'w-bw',
            routineName: 'Calisthenics',
            recordExerciseIds: const [],
            sets: const [
              {
                'id': 'b1',
                'exercise_id': 'ex-pull',
                'exercise_name': 'Pull ups',
                'set_number': 1,
                'reps': 12,
                'weight_kg': 0.0,
              },
              {
                'id': 'b2',
                'exercise_id': 'ex-pull',
                'exercise_name': 'Pull ups',
                'set_number': 2,
                'reps': 10,
                'weight_kg': 0.0,
              },
            ],
          ),
          _session(id: 'w-empty', sets: const []),
        ],
      );
      final backend = FakeBackend([user]);
      final (container, _) = await _pumpApp(tester, backend, now: today);

      // No feedback, no note, null routine name -> "Workout"
      container.read(routerProvider).push('/workout/w-plain');
      await tester.pumpAndSettle();
      expect(find.text('Workout'), findsOneWidget);
      expect(find.text('effort, very hard'), findsNothing);
      expect(find.text('Your note'), findsNothing);

      // All bodyweight -> reps in this workout, no "0 kg"
      container.read(routerProvider).push('/workout/w-bw');
      await tester.pumpAndSettle();
      expect(find.text('22 reps'), findsWidgets);
      expect(find.text('reps in this workout'), findsOneWidget);
      expect(find.textContaining('0 kg'), findsNothing);

      // No sets
      container.read(routerProvider).push('/workout/w-empty');
      await tester.pumpAndSettle();
      expect(find.text('No sets were logged in this workout.'), findsOneWidget);
      expect(find.text('lifted in this workout'), findsNothing);

      // 404 -> no Try again, button back to Workouts
      container.read(routerProvider).push('/workout/does-not-exist');
      await tester.pumpAndSettle();
      expect(find.text('This workout is no longer here.'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      expect(find.text('Back to Workouts'), findsOneWidget);

      // 500 -> Try again works (use a fresh workout id not cached on the stack)
      backend.failWorkoutDetail = true;
      container.read(routerProvider).push('/workout/w-fail');
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      backend.failWorkoutDetail = false;
      user.workoutSessions.add(
        _session(id: 'w-fail', routineName: 'Retry Day'),
      );
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Retry Day'), findsOneWidget);
    },
  );

  testWidgets('held calendar tap ignores double tap', (tester) async {
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      workoutSessions: [_session(id: 'w-1')],
    );
    final hold = Completer<void>();
    final backend = FakeBackend([user])..holdWorkoutHistory = hold;
    await _pumpApp(tester, backend, now: today);

    final day = find.bySemanticsLabel('Tuesday 15 December, workout done');
    // Tap twice before pumping so the second tap hits the handler while the
    // chip is still enabled and only the _loadingDay guard can block it.
    await tester.tap(day);
    await tester.tap(day);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(backend.workoutHistoryDaysQueries, hasLength(1));

    hold.complete();
    await tester.pumpAndSettle();
    expect(find.text('Push Day A'), findsOneWidget);
  });

  testWidgets('leaving tab while calendar tap is held does not push workout', (
    tester,
  ) async {
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      workoutSessions: [_session(id: 'w-1')],
    );
    final hold = Completer<void>();
    final backend = FakeBackend([user])..holdWorkoutHistory = hold;
    final (container, _) = await _pumpApp(tester, backend, now: today);

    await tester.tap(
      find.bySemanticsLabel('Tuesday 15 December, workout done'),
    );
    await tester.pump();
    container.read(routerProvider).go('/today');
    await tester.pumpAndSettle();

    hold.complete();
    await tester.pumpAndSettle();
    expect(find.text('Push Day A'), findsNothing);
    expect(find.text('lifted in this workout'), findsNothing);
  });
}
