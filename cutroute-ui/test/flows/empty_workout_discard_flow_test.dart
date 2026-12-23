import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/theme/theme.dart';
import 'package:cutroute/features/recovery/recovery_providers.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_progress_providers.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/fake_backend.dart';

FinishResult _emptyFinishResult(String id) => FinishResult(
  session: WorkoutSession(
    id: id,
    startTime: DateTime.utc(2026, 12, 23, 10, 0),
    endTime: DateTime.utc(2026, 12, 23, 10, 5),
    status: 'completed',
    localDate: '2026-12-23',
  ),
  setsLogged: 0,
  durationMinutes: 5,
  muscleGroups: const [],
);

Future<ProviderContainer> _pumpAppAtEmptyFeedback(
  WidgetTester tester,
  FakeBackend backend, {
  String sessionId = 'sess-empty-1',
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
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
      workoutsClockProvider.overrideWithValue(
        () => DateTime.utc(2026, 12, 23, 12, 0),
      ),
    ],
  );
  addTearDown(container.dispose);
  container.read(apiClientProvider).dio.httpClientAdapter = backend;

  // Keep every workout-listing provider alive before discarding so we can
  // assert that a successful discard reloads all of them.
  final subs = [
    container.listen(workoutCalendarProvider, (_, _) {}),
    container.listen(workoutMonthCalendarProvider('2026-11'), (_, _) {}),
    container.listen(workoutStatsProvider, (_, _) {}),
    container.listen(recoveryHistoryProvider, (_, _) {}),
    container.listen(muscleRecoveryProvider, (_, _) {}),
  ];
  addTearDown(() {
    for (final s in subs) {
      s.close();
    }
  });

  final router = container.read(routerProvider);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.darkTheme,
        routerConfig: router,
      ),
    ),
  );
  router.go('/workout-feedback', extra: _emptyFinishResult(sessionId));
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets(
    'discard from No sets logged leaves and reloads calendar, progress, history and recovery',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        workoutSessions: [
          {
            'id': 'sess-empty-1',
            'start_time': '2026-12-23T10:00:00Z',
            'end_time': '2026-12-23T10:05:00Z',
            'status': 'completed',
            'local_date': '2026-12-23',
            'sets': [],
          },
        ],
      );
      final backend = FakeBackend([user]);

      await _pumpAppAtEmptyFeedback(tester, backend);

      expect(find.text('No sets logged'), findsOneWidget);

      final calCallsBefore = backend.workoutCalendarMonthQueries.length;
      final decCallsBefore = backend.workoutCalendarMonthQueries
          .where((m) => m == '2026-12')
          .length;
      final novCallsBefore = backend.workoutCalendarMonthQueries
          .where((m) => m == '2026-11')
          .length;
      final statsBefore = backend.workoutStatsCallCount;
      final historyBefore = backend.workoutHistoryCallCount;
      final recoveryBefore = backend.workoutRecoveryCallCount;

      final discardButton = find.widgetWithText(
        ElevatedButton,
        'Discard workout',
      );
      final onPressed = tester.widget<ElevatedButton>(discardButton).onPressed!;
      onPressed();
      onPressed();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(discardButton.last);
      await tester.pumpAndSettle();

      expect(backend.workoutDeleteCalls, ['sess-empty-1']);
      expect(user.workoutSessions.first['status'], 'cancelled');
      expect(find.text('No sets logged'), findsNothing);
      expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);

      // Every workout-listing provider was reloaded.
      expect(
        backend.workoutCalendarMonthQueries.length,
        greaterThan(calCallsBefore),
      );
      expect(
        backend.workoutCalendarMonthQueries.where((m) => m == '2026-12').length,
        greaterThan(decCallsBefore),
      );
      expect(
        backend.workoutCalendarMonthQueries.where((m) => m == '2026-11').length,
        greaterThan(novCallsBefore),
      );
      expect(backend.workoutStatsCallCount, greaterThan(statsBefore));
      expect(backend.workoutHistoryCallCount, greaterThan(historyBefore));
      expect(backend.workoutRecoveryCallCount, greaterThan(recoveryBefore));
    },
  );

  testWidgets(
    'failed discard stays on No sets logged, keeps workout, and double tap sends one request',
    (tester) async {
      final user = FakeUser(
        email: 'a@test.com',
        accessToken: 'tok-a',
        workoutSessions: [
          {
            'id': 'sess-empty-2',
            'start_time': '2026-12-23T10:00:00Z',
            'end_time': '2026-12-23T10:05:00Z',
            'status': 'completed',
            'local_date': '2026-12-23',
            'sets': [],
          },
        ],
      );
      final backend = FakeBackend([user])..failWorkoutDelete = true;

      await _pumpAppAtEmptyFeedback(tester, backend, sessionId: 'sess-empty-2');

      final calCallsBefore = backend.workoutCalendarMonthQueries.length;
      final statsBefore = backend.workoutStatsCallCount;

      final discardButton = find.widgetWithText(
        ElevatedButton,
        'Discard workout',
      );
      final onPressed = tester.widget<ElevatedButton>(discardButton).onPressed!;
      onPressed();
      onPressed();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(discardButton.last);
      await tester.pumpAndSettle();

      expect(backend.workoutDeleteCalls, ['sess-empty-2']);
      expect(user.workoutSessions.first['status'], 'completed');
      expect(find.text('No sets logged'), findsOneWidget);
      expect(backend.workoutCalendarMonthQueries.length, calCallsBefore);
      expect(backend.workoutStatsCallCount, statsBefore);

      // Double-tapping Try again while a request is in flight sends only one request.
      final gate = Completer<void>();
      backend
        ..failWorkoutDelete = false
        ..holdWorkoutDelete = gate;
      await tester.tap(find.text('Try again'));
      await tester.tap(find.text('Try again'), warnIfMissed: false);
      gate.complete();
      await tester.pumpAndSettle();
      expect(backend.workoutDeleteCalls, ['sess-empty-2', 'sess-empty-2']);
      expect(find.text('No sets logged'), findsNothing);
      expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
    },
  );
}
