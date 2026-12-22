import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/utils/consent_store.dart';
import 'package:cutroute/core/widgets/kinetic_button.dart';
import 'package:cutroute/features/auth/auth_controller.dart';
import 'package:cutroute/features/lifts/lift_providers.dart';
import 'package:cutroute/features/nutrition/meal_photo_draft_store.dart';
import 'package:cutroute/features/nutrition/photo_consent_store.dart';
import 'package:cutroute/features/reviews/review_providers.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/main.dart';
import '../test_utils/fake_backend.dart';

Map<String, dynamic> _point({
  required String id,
  required String date,
  required double topWeight,
  required int topReps,
  required double est1rm,
  required double volume,
  bool isPr = false,
  List<Map<String, dynamic>>? sets,
}) => {
  'session_id': id,
  'local_date': date,
  'top_weight_kg': topWeight,
  'top_reps': topReps,
  'est_1rm_kg': est1rm,
  'volume_kg': volume,
  'is_pr': isPr,
  'sets':
      sets ??
      [
        {'set_number': 1, 'reps': topReps, 'weight_kg': topWeight},
      ],
};

Future<(ProviderContainer, InMemoryTokenStore)> _pumpApp(
  WidgetTester tester,
  FakeBackend backend, {
  required DateTime now,
  String token = 'tok-a',
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  final store = InMemoryTokenStore(
    Tokens(access: token, refresh: 'refresh-$token'),
  );
  final container = ProviderContainer(
    overrides: [
      tokenStoreProvider.overrideWithValue(store),
      timezoneProvider.overrideWithValue(() async => 'UTC'),
      liftsClockProvider.overrideWithValue(() => now),
      workoutsClockProvider.overrideWithValue(() => now),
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

  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const CutRouteApp()),
  );
  await tester.pumpAndSettle();
  return (container, store);
}

void main() {
  final today = DateTime(2026, 12, 15, 19, 0);

  testWidgets('redirects to /workouts when exercise name extra is missing', (
    tester,
  ) async {
    final user = FakeUser(email: 'a@test.com', accessToken: 'tok-a');
    final backend = FakeBackend([user]);
    final (container, _) = await _pumpApp(tester, backend, now: today);

    container.read(routerProvider).go('/lifts/ex-bench');
    await tester.pumpAndSettle();
    expect(find.text('Workouts'), findsWidgets);
    expect(find.text('Heaviest weight'), findsNothing);
  });

  testWidgets('shows lift detail, switches ranges, and respects bodyweight', (
    tester,
  ) async {
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      exerciseHistory: {
        'ex-bench': [
          _point(
            id: 'old',
            date: '2026-06-01',
            topWeight: 60,
            topReps: 8,
            est1rm: 76,
            volume: 1500,
          ),
          _point(
            id: 'm1',
            date: '2026-10-06',
            topWeight: 70,
            topReps: 8,
            est1rm: 88,
            volume: 2000,
          ),
          _point(
            id: 'm2',
            date: '2026-12-15',
            topWeight: 80,
            topReps: 8,
            est1rm: 101,
            volume: 2320,
            isPr: true,
            sets: [
              {'set_number': 1, 'reps': 8, 'weight_kg': 80.0},
              {'set_number': 2, 'reps': 8, 'weight_kg': 80.0},
              {'set_number': 3, 'reps': 7, 'weight_kg': 80.0},
              {'set_number': 4, 'reps': 6, 'weight_kg': 80.0},
            ],
          ),
        ],
        'ex-pull': [
          _point(
            id: 'bw1',
            date: '2026-12-01',
            topWeight: 0,
            topReps: 10,
            est1rm: 0,
            volume: 0,
            sets: [
              {'set_number': 1, 'reps': 10, 'weight_kg': 0.0},
              {'set_number': 2, 'reps': 8, 'weight_kg': 0.0},
            ],
          ),
        ],
      },
    );
    final backend = FakeBackend([user]);
    final (container, _) = await _pumpApp(tester, backend, now: today);

    container
        .read(routerProvider)
        .push('/lifts/ex-bench', extra: 'Bench press');
    await tester.pumpAndSettle();

    expect(backend.liftHistoryLimitQueries.last, 500);
    expect(find.text('Bench press'), findsOneWidget);
    expect(find.text('101 kg'), findsOneWidget);
    expect(
      find.text('estimated one-rep max, up 13 kg in 10 weeks'),
      findsOneWidget,
    );
    expect(find.text('Heaviest weight'), findsOneWidget);
    expect(find.text('Volume'), findsOneWidget);
    expect(find.text('80 kg × 8, 8, 7, 6'), findsOneWidget);
    expect(find.text('15 Dec, 2,320 kg in total'), findsOneWidget);
    expect(find.text('Best'), findsOneWidget);

    // Switch to 4 weeks: only 1 session in range.
    await tester.tap(find.text('4 weeks'));
    await tester.pumpAndSettle();
    expect(find.text('1'), findsWidgets);
    expect(find.text('best estimated one-rep max'), findsOneWidget);

    // Switch to 1 year: includes June session (up 25 kg).
    await tester.tap(find.text('1 year'));
    await tester.pumpAndSettle();
    expect(find.text('3'), findsWidgets);

    // Open bodyweight exercise.
    container.read(routerProvider).push('/lifts/ex-pull', extra: 'Pull ups');
    await tester.pumpAndSettle();
    expect(find.text('Most reps in a set'), findsOneWidget);
    expect(find.text('Total reps'), findsOneWidget);
    expect(find.text('10, 8 reps'), findsOneWidget);
    expect(find.text('1 Dec, 18 reps in total'), findsOneWidget);
    expect(find.textContaining('0 kg'), findsNothing);
  });

  testWidgets('handles empty history, out-of-range history, and error retry', (
    tester,
  ) async {
    final user = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      exerciseHistory: {
        'ex-empty': [],
        'ex-old': [
          _point(
            id: 'old',
            date: '2026-06-01',
            topWeight: 60,
            topReps: 8,
            est1rm: 76,
            volume: 1500,
          ),
        ],
      },
    );
    final backend = FakeBackend([user]);
    final (container, _) = await _pumpApp(tester, backend, now: today);

    // Empty ever
    container.read(routerProvider).push('/lifts/ex-empty', extra: 'Dips');
    await tester.pumpAndSettle();
    expect(find.text('Log a workout to see your lifts'), findsOneWidget);

    // Out of default 12-week range, but older exists -> chips stay
    container.read(routerProvider).push('/lifts/ex-old', extra: 'Squat');
    await tester.pumpAndSettle();
    expect(find.textContaining('longer range'), findsOneWidget);
    await tester.tap(find.text('1 year'));
    await tester.pumpAndSettle();
    expect(find.text('76 kg'), findsOneWidget);

    // Error then retry
    backend.failLiftHistory = true;
    container.read(routerProvider).push('/lifts/ex-fail', extra: 'Deadlift');
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);

    backend.failLiftHistory = false;
    user.exerciseHistory['ex-fail'] = [
      _point(
        id: 'dl1',
        date: '2026-12-10',
        topWeight: 120,
        topReps: 5,
        est1rm: 140,
        volume: 600,
      ),
    ];
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('140 kg'), findsOneWidget);
  });

  testWidgets('sign-out with held lift request shows nothing of first user', (
    tester,
  ) async {
    final userA = FakeUser(
      email: 'a@test.com',
      accessToken: 'tok-a',
      exerciseHistory: {
        'ex-bench': [
          _point(
            id: 'a1',
            date: '2026-12-15',
            topWeight: 150,
            topReps: 5,
            est1rm: 175,
            volume: 3000,
          ),
        ],
      },
    );
    final userB = FakeUser(
      email: 'b@test.com',
      accessToken: 'tok-b',
      exerciseHistory: {
        'ex-bench': [
          _point(
            id: 'b1',
            date: '2026-12-15',
            topWeight: 40,
            topReps: 10,
            est1rm: 53,
            volume: 1200,
          ),
        ],
      },
    );
    final backend = FakeBackend([userA, userB]);
    final hold = Completer<void>();
    backend.holdLiftHistory = hold;

    final (container, _) = await _pumpApp(tester, backend, now: today);
    container
        .read(routerProvider)
        .push('/lifts/ex-bench', extra: 'Bench press');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Sign out while user A's request is held, then sign in as user B.
    final signOutFuture = container
        .read(authControllerProvider.notifier)
        .signOut();
    await tester.pump();
    await signOutFuture;
    hold.complete();
    backend.holdLiftHistory = null;
    await tester.pumpAndSettle();

    // Sign in as user B through the real sign-in screen.
    container.read(routerProvider).go('/signin');
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'b@test.com');
    await tester.enterText(fields.at(1), 'password');
    await tester.tap(find.widgetWithText(KineticButton, 'Sign In'));
    await tester.pumpAndSettle();

    container
        .read(routerProvider)
        .push('/lifts/ex-bench', extra: 'Bench press');
    await tester.pumpAndSettle();
    expect(find.text('175 kg'), findsNothing);
    expect(find.text('53 kg'), findsOneWidget);
  }, timeout: const Timeout(Duration(seconds: 20)));
}
