import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/auth/user_state_reset.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/rest_alert.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/features/workouts/workout_start_flow.dart';
import 'package:cutroute/screens/active_workout_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../../test_utils/fake_lift_repository.dart';
import '../../test_utils/fake_profile_repository.dart';
import '../../test_utils/fake_rest_alert.dart';

class _MockWorkoutRepo extends Mock implements WorkoutRepository {}

class _MockRoutineRepo extends Mock implements RoutineRepository {}

class _FakeLoggedSet extends Fake implements LoggedSet {}

const _routineA = Routine(
  id: 'r-a',
  name: 'Push Day',
  exercises: [
    RoutineExercise(
      id: 're-1',
      exerciseId: 'ex-1',
      name: 'Bench Press',
      muscleGroup: MuscleGroup.chest,
      sortOrder: 1,
      targetSets: 3,
      targetRepsMin: 8,
      startWeightKg: 40,
    ),
  ],
);

const _routineB = Routine(
  id: 'r-b',
  name: 'Pull Day',
  exercises: [
    RoutineExercise(
      id: 're-2',
      exerciseId: 'ex-2',
      name: 'Barbell Row',
      muscleGroup: MuscleGroup.back,
      sortOrder: 1,
      targetSets: 3,
      targetRepsMin: 8,
      startWeightKg: 60,
    ),
  ],
);

WorkoutSession _session(String id, {String routineId = 'r-a'}) =>
    WorkoutSession(
      id: id,
      routineId: routineId,
      startTime: DateTime(2026, 12, 28, 10, 0),
      status: 'in_progress',
      localDate: '2026-12-28',
      sets: const [],
    );

void main() {
  setUpAll(() => registerFallbackValue(_FakeLoggedSet()));

  late _MockWorkoutRepo workoutRepo;
  late _MockRoutineRepo routineRepo;
  late FakeRestAlert alert;

  setUp(() {
    workoutRepo = _MockWorkoutRepo();
    routineRepo = _MockRoutineRepo();
    alert = FakeRestAlert();
    when(
      () => routineRepo.list(),
    ).thenAnswer((_) async => [_routineA, _routineB]);
    when(() => workoutRepo.calendar(any())).thenAnswer((_) async => []);
    when(() => workoutRepo.previous(any())).thenAnswer((_) async => null);
  });

  group('RestAlert wiring in ActiveWorkoutController', () {
    ProviderContainer makeContainer() {
      final container = ProviderContainer(
        overrides: [
          workoutRepositoryProvider.overrideWithValue(workoutRepo),
          restAlertProvider.overrideWithValue(alert),
          liftRepositoryProvider.overrideWithValue(const EmptyLiftRepository()),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    Future<void> startWorkout(ProviderContainer container) async {
      when(() => workoutRepo.active()).thenAnswer((_) async => null);
      when(
        () => workoutRepo.start(
          clientId: any(named: 'clientId'),
          routineId: 'r-a',
        ),
      ).thenAnswer((_) async => _session('s-1'));
      await container
          .read(activeWorkoutControllerProvider.notifier)
          .start(_routineA);
    }

    test('successful logSet schedules; skipRest cancels', () async {
      final container = makeContainer();
      await startWorkout(container);
      when(
        () => workoutRepo.logSet('s-1', any()),
      ).thenAnswer((inv) async => inv.positionalArguments[1] as LoggedSet);

      await container.read(activeWorkoutControllerProvider.notifier).logSet();
      expect(alert.scheduled.length, 1);
      expect(alert.cancelCount, 0);

      container.read(activeWorkoutControllerProvider.notifier).skipRest();
      expect(alert.cancelCount, 1);
    });

    test('failed logSet stops the timer and cancels the alert', () async {
      final container = makeContainer();
      await startWorkout(container);
      when(
        () => workoutRepo.logSet('s-1', any()),
      ).thenAnswer((_) async => throw const ApiException.offline());

      await container.read(activeWorkoutControllerProvider.notifier).logSet();
      expect(alert.scheduled.length, 1);
      expect(alert.cancelCount, 1);
      expect(container.read(restTimerProvider).isActive, isFalse);
    });

    test('finish cancels the alert', () async {
      final container = makeContainer();
      await startWorkout(container);
      when(() => workoutRepo.finish('s-1')).thenAnswer(
        (_) async => FinishResult(
          session: _session('s-1'),
          setsLogged: 0,
          durationMinutes: 10,
          muscleGroups: const [],
        ),
      );
      container.read(restTimerProvider).start(60);
      alert.reset();

      await container.read(activeWorkoutControllerProvider.notifier).finish();
      expect(alert.cancelCount, 1);
    });

    test('discard cancels the alert', () async {
      final container = makeContainer();
      await startWorkout(container);
      when(() => workoutRepo.discard('s-1')).thenAnswer((_) async {});
      container.read(restTimerProvider).start(60);
      alert.reset();

      await container.read(activeWorkoutControllerProvider.notifier).discard();
      expect(alert.cancelCount, 1);
    });

    test(
      'sign out cancels through restAlertProvider even if restTimerProvider was never read',
      () {
        final container = makeContainer();
        container.read(
          Provider<void>((ref) {
            resetUserScopedProviders(ref);
          }),
        );
        expect(alert.cancelCount, 1);
      },
    );

    test(
      'throwing RestAlert does not break set logging or stop timer',
      () async {
        alert.throwOnSchedule = true;
        alert.throwOnCancel = true;
        final container = makeContainer();
        await startWorkout(container);
        when(
          () => workoutRepo.logSet('s-1', any()),
        ).thenAnswer((inv) async => inv.positionalArguments[1] as LoggedSet);

        await container.read(activeWorkoutControllerProvider.notifier).logSet();
        expect(container.read(restTimerProvider).isActive, isTrue);
        final state = container.read(activeWorkoutControllerProvider).value!;
        expect(state.exercises.first.logged.length, 1);
      },
    );
  });

  group('RestAlert wiring in screens and flows', () {
    testWidgets(
      'leaving ActiveWorkoutScreen while workout stays open does not cancel alert',
      (tester) async {
        when(() => workoutRepo.active()).thenAnswer((_) async => null);
        when(
          () => workoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-a',
          ),
        ).thenAnswer((_) async => _session('s-1'));

        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            restAlertProvider.overrideWithValue(alert),
            liftRepositoryProvider.overrideWithValue(
              const EmptyLiftRepository(),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(activeWorkoutControllerProvider.notifier)
            .start(_routineA);
        container.read(restTimerProvider).start(60);
        alert.reset();

        final router = GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const Scaffold(body: Text('HOME')),
            ),
            GoRoute(
              path: '/active-workout',
              builder: (_, _) => const ActiveWorkoutScreen(),
            ),
          ],
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        router.push('/active-workout');
        await tester.pumpAndSettle();

        router.pop();
        await tester.pumpAndSettle();

        expect(find.text('HOME'), findsOneWidget);
        expect(alert.cancelCount, 0);
        expect(container.read(restTimerProvider).isActive, isTrue);

        // Stop before testWidgets checks for pending periodic timers.
        container.read(restTimerProvider).stop();
      },
    );

    testWidgets(
      'Discard and start new stops the running rest timer and cancels the alert',
      (tester) async {
        when(() => workoutRepo.discard('s-old')).thenAnswer((_) async {});
        when(
          () => workoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-b',
          ),
        ).thenAnswer((_) async => _session('s-new', routineId: 'r-b'));

        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            restAlertProvider.overrideWithValue(alert),
            routineRepositoryProvider.overrideWithValue(routineRepo),
          ],
        );
        addTearDown(container.dispose);
        container.read(restTimerProvider).start(60);
        alert.reset();

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Consumer(
                builder: (context, ref, _) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () => showUnfinishedWorkoutDialog(
                      context,
                      ref,
                      _routineB,
                      _session('s-old'),
                      onPushActiveWorkout: () {},
                      onDiscardedAndStarted: () {},
                    ),
                    child: const Text('Open conflict'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open conflict'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Discard and start new'));
        await tester.pumpAndSettle();

        verify(() => workoutRepo.discard('s-old')).called(1);
        expect(alert.cancelCount, 1);
        expect(container.read(restTimerProvider).isActive, isFalse);
      },
    );

    testWidgets(
      'Resume card Discard cancels alert on success and keeps it on failure',
      (tester) async {
        var shouldFail = true;
        when(
          () => workoutRepo.active(),
        ).thenAnswer((_) async => _session('s-1'));
        when(() => workoutRepo.discard('s-1')).thenAnswer((_) async {
          if (shouldFail) throw const ApiException.offline();
        });

        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            restAlertProvider.overrideWithValue(alert),
            routineRepositoryProvider.overrideWithValue(routineRepo),
            profileRepositoryProvider.overrideWithValue(
              FakeProfileRepository(),
            ),
          ],
        );
        addTearDown(container.dispose);
        container.read(restTimerProvider).start(60);
        alert.reset();

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: WorkoutsRoutinesScreen()),
          ),
        );
        await tester.pumpAndSettle();

        // Failing discard must NOT cancel the running rest timer or alert.
        await tester.tap(find.text('Discard'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(ElevatedButton, 'Discard workout'),
        );
        await tester.pumpAndSettle();
        expect(alert.cancelCount, 0);
        expect(container.read(restTimerProvider).isActive, isTrue);

        // Successful discard stops the timer and cancels the alert.
        shouldFail = false;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(alert.cancelCount, 1);
        expect(container.read(restTimerProvider).isActive, isFalse);
      },
    );
  });
}
