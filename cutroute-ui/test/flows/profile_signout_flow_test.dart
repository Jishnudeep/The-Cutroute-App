import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/auth/auth_controller.dart';
import 'package:cutroute/features/routines/routine_editor_controller.dart';
import 'package:cutroute/features/routines/routine_list_controller.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/main.dart';
import 'package:cutroute/screens/profile_screen.dart';
import 'package:cutroute/screens/today_screen.dart';
import 'package:cutroute/screens/welcome_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/fake_backend.dart';
import '../test_utils/layout_harness.dart';

Map<String, dynamic> _routineJson(String id, String name) => {
  'id': id,
  'name': name,
  'exercises': [
    {
      'id': 're-$id',
      'exercise_id': 'ex-$id',
      'name': 'Bench Press',
      'muscle_group': 'chest',
      'sort_order': 1,
      'target_sets': 3,
      'target_reps_min': 8,
      'target_reps_max': 12,
      'start_weight_kg': 40.0,
    },
  ],
};

Map<String, dynamic> _sessionJson(String id, String routineId, int sets) => {
  'id': id,
  'routine_id': routineId,
  'start_time': DateTime.now()
      .subtract(const Duration(minutes: 20))
      .toUtc()
      .toIso8601String(),
  'status': 'in_progress',
  'local_date': '2026-12-12',
  'sets': [
    for (var i = 1; i <= sets; i++)
      {
        'client_id': 'c-$id-$i',
        'exercise_id': 'ex-$routineId',
        'set_number': i,
        'reps': 10,
        'weight_kg': 40.0,
      },
  ],
};

void main() {
  late FakeBackend backend;
  late InMemoryTokenStore tokenStore;
  late ProviderContainer container;

  Future<void> pumpApp(WidgetTester tester, {required bool signedInAsA}) async {
    backend = FakeBackend([
      FakeUser(
        email: 'a@example.com',
        accessToken: 'tok-a',
        routines: [_routineJson('r-a', 'Push A')],
        activeSession: _sessionJson('s-a', 'r-a', 2),
      ),
      FakeUser(
        email: 'b@example.com',
        accessToken: 'tok-b',
        routines: [_routineJson('r-b', 'Legs B')],
      ),
    ]);
    tokenStore = InMemoryTokenStore(
      signedInAsA ? const Tokens(access: 'tok-a', refresh: 'ref-a') : null,
    );
    container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(tokenStore),
        timezoneProvider.overrideWithValue(() async => 'UTC'),
      ],
    );
    addTearDown(container.dispose);
    container.read(apiClientProvider).dio.httpClientAdapter = backend;

    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const CutRouteApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openProfile(WidgetTester tester) async {
    final todayAvatar = find.byTooltip('Profile');
    if (todayAvatar.evaluate().isNotEmpty) {
      await tester.tap(todayAvatar);
    } else {
      await tester.tap(find.byTooltip('Profile and settings'));
    }
    await tester.pumpAndSettle();
  }

  group('Profile screen and sign-out', () {
    testWidgets('the gear on Workouts opens the profile with the email', (
      tester,
    ) async {
      await pumpApp(tester, signedInAsA: true);
      expect(find.byType(TodayScreen), findsOneWidget);
      await tester.tap(find.text('Workouts'));
      await tester.pumpAndSettle();
      expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);

      await openProfile(tester);

      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.text('a@example.com'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
      expectMinTapTarget(tester, find.byType(BackButton));
    });

    testWidgets(
      'Sign out reaches the signed-out state and welcome screen while the server call hangs',
      (tester) async {
        await pumpApp(tester, signedInAsA: true);
        backend.hangSignOut = true;
        await openProfile(tester);

        await tester.tap(find.text('Sign out'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle(
          const Duration(milliseconds: 100),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 2),
        );

        expect(container.read(authControllerProvider), AuthState.signedOut);
        expect(find.byType(WelcomeScreen), findsOneWidget);
        expect(await tokenStore.read(), isNull);
        // The server was still told, with the token the person had.
        expect(backend.signOutAuthHeaders, ['Bearer tok-a']);
        expect(find.textContaining('session ended'), findsNothing);

        // Let the hanging request run into its own deadline.
        await tester.pump(const Duration(seconds: 60));
      },
    );

    testWidgets('Sign out still works when the server answers an error', (
      tester,
    ) async {
      await pumpApp(tester, signedInAsA: true);
      backend.failSignOut = true;
      await openProfile(tester);

      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();

      expect(container.read(authControllerProvider), AuthState.signedOut);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(await tokenStore.read(), isNull);
      // A 500 or 401 from the server must not look like an expired session.
      expect(find.textContaining('session ended'), findsNothing);
    });

    testWidgets(
      'after signing out and signing in as a second user nothing of the first user remains',
      (tester) async {
        await pumpApp(tester, signedInAsA: true);
        await tester.tap(find.text('Workouts'));
        await tester.pumpAndSettle();

        // User A has a routine, an open workout and a half-built routine.
        expect(find.text('Push A'), findsOneWidget);
        expect(find.text('Resume workout'), findsOneWidget);
        container
            .read(routineEditorControllerProvider.notifier)
            .setName('A draft');
        container
            .read(routineEditorControllerProvider.notifier)
            .addExercise(
              const Exercise(
                id: 'ex-x',
                name: 'Row',
                muscleGroup: MuscleGroup.back,
              ),
            );
        final routineA = container
            .read(routineListControllerProvider)
            .requireValue
            .single;
        final sessionA = WorkoutSession.fromJson(_sessionJson('s-a', 'r-a', 2));
        // Futures that touch the fake network only finish while time is pumped.
        unawaited(
          container
              .read(activeWorkoutControllerProvider.notifier)
              .resume(routineA, sessionA),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(activeWorkoutControllerProvider).value,
          isNotNull,
        );

        await openProfile(tester);
        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();
        expect(find.byType(WelcomeScreen), findsOneWidget);

        // User B signs in through the real screens.
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(0), 'b@example.com');
        await tester.enterText(find.byType(TextField).at(1), 'password123');
        await tester.ensureVisible(find.text('Sign in'));
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();

        expect(find.byType(TodayScreen), findsOneWidget);
        await tester.tap(find.text('Workouts'));
        await tester.pumpAndSettle();
        expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
        expect(find.text('Legs B'), findsOneWidget);
        expect(find.text('Push A'), findsNothing);
        expect(find.text('Resume workout'), findsNothing);

        final draft = container.read(routineEditorControllerProvider);
        expect(draft.name, isEmpty);
        expect(draft.exercises, isEmpty);
        expect(container.read(activeWorkoutControllerProvider).value, isNull);

        await openProfile(tester);
        expect(find.text('b@example.com'), findsOneWidget);
        expect(find.text('a@example.com'), findsNothing);
      },
    );
  });
}
