import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';

class MockWorkoutRepository extends Mock implements WorkoutRepository {}

class FakeLoggedSet extends Fake implements LoggedSet {}

void main() {
  setUpAll(() {
    registerFallbackValue(FakeLoggedSet());
  });

  group('ActiveWorkoutController', () {
    late MockWorkoutRepository mockRepo;
    late ProviderContainer container;

    const testExercise = RoutineExercise(
      id: 're-1',
      exerciseId: 'ex-1',
      name: 'Bench Press',
      muscleGroup: MuscleGroup.chest,
      sortOrder: 1,
      targetSets: 3,
      targetRepsMin: 8,
      targetRepsMax: 12,
      startWeightKg: 40.0,
    );

    const testRoutine = Routine(
      id: 'rot-1',
      name: 'Chest Day',
      exercises: [testExercise],
    );

    final testSession = WorkoutSession(
      id: 'sess-1',
      routineId: 'rot-1',
      startTime: DateTime(2026, 10, 23, 10, 0),
      status: 'in_progress',
      localDate: '2026-10-23',
      sets: const [],
    );

    setUp(() {
      mockRepo = MockWorkoutRepository();
      container = ProviderContainer(
        overrides: [workoutRepositoryProvider.overrideWithValue(mockRepo)],
      );
    });

    tearDown(() {
      container.dispose();
    });

    test(
      'adjustWeight clamps at 0 and 1000, adjustReps clamps at 0 and 100',
      () async {
        when(() => mockRepo.active()).thenAnswer((_) async => null);
        when(
          () => mockRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'rot-1',
          ),
        ).thenAnswer((_) async => testSession);
        when(() => mockRepo.previous('ex-1')).thenAnswer((_) async => null);

        final controller = container.read(
          activeWorkoutControllerProvider.notifier,
        );
        await controller.start(testRoutine);

        var state = container.read(activeWorkoutControllerProvider).value!;
        expect(state.weightKg, 40.0);

        // Decrement below 0
        controller.setWeight(1.0);
        controller.adjustWeight(-2.5);
        state = container.read(activeWorkoutControllerProvider).value!;
        expect(state.weightKg, 0.0);

        controller.adjustWeight(-5.0);
        state = container.read(activeWorkoutControllerProvider).value!;
        expect(state.weightKg, 0.0);

        // Above 1000
        controller.setWeight(999.0);
        controller.adjustWeight(5.0);
        state = container.read(activeWorkoutControllerProvider).value!;
        expect(state.weightKg, 1000.0);

        // Reps clamping
        controller.setReps(0);
        controller.adjustReps(-1);
        state = container.read(activeWorkoutControllerProvider).value!;
        expect(state.reps, 0);

        controller.setReps(100);
        controller.adjustReps(5);
        state = container.read(activeWorkoutControllerProvider).value!;
        expect(state.reps, 100);
      },
    );

    test(
      'prefill order is last-set, then previous, then starting weight',
      () async {
        // 1. Starting weight fallback (no previous, no logged sets)
        when(() => mockRepo.active()).thenAnswer((_) async => null);
        when(
          () => mockRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'rot-1',
          ),
        ).thenAnswer((_) async => testSession);
        when(() => mockRepo.previous('ex-1')).thenAnswer((_) async => null);

        final controller = container.read(
          activeWorkoutControllerProvider.notifier,
        );
        await controller.start(testRoutine);
        var state = container.read(activeWorkoutControllerProvider).value!;
        expect(state.weightKg, 40.0);
        expect(state.reps, 8);

        // 2. Previous sets fallback
        final container2 = ProviderContainer(
          overrides: [workoutRepositoryProvider.overrideWithValue(mockRepo)],
        );
        final prev = PreviousSets(
          localDate: '2026-10-20',
          sets: const [PreviousSetItem(setNumber: 1, weightKg: 50.0, reps: 10)],
        );
        when(() => mockRepo.previous('ex-1')).thenAnswer((_) async => prev);

        final controller2 = container2.read(
          activeWorkoutControllerProvider.notifier,
        );
        await controller2.start(testRoutine);
        state = container2.read(activeWorkoutControllerProvider).value!;
        expect(state.weightKg, 50.0);
        expect(state.reps, 10);
        container2.dispose();
      },
    );

    test(
      'logSet sends one request with client_id and on error restores previous state and keeps error',
      () async {
        when(() => mockRepo.active()).thenAnswer((_) async => null);
        when(
          () => mockRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'rot-1',
          ),
        ).thenAnswer((_) async => testSession);
        when(() => mockRepo.previous('ex-1')).thenAnswer((_) async => null);

        when(
          () => mockRepo.logSet(any(), any()),
        ).thenThrow(Exception('Network timeout'));

        final controller = container.read(
          activeWorkoutControllerProvider.notifier,
        );
        await controller.start(testRoutine);

        final stateBefore = container
            .read(activeWorkoutControllerProvider)
            .value!;
        expect(stateBefore.currentSet, 1);
        expect(stateBefore.exercises.first.logged, isEmpty);

        // Attempt logSet
        await controller.logSet();

        final stateAfter = container
            .read(activeWorkoutControllerProvider)
            .value!;
        expect(stateAfter.currentSet, 1);
        expect(stateAfter.exercises.first.logged, isEmpty);
        expect(stateAfter.error, isNotNull);
        expect(stateAfter.isLogging, isFalse);
      },
    );

    test(
      'resending after a timeout reuses the same client_id (Review Focus 1)',
      () async {
        when(() => mockRepo.active()).thenAnswer((_) async => null);
        when(
          () => mockRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'rot-1',
          ),
        ).thenAnswer((_) async => testSession);
        when(() => mockRepo.previous('ex-1')).thenAnswer((_) async => null);

        final capturedClientIds = <String>[];
        var callCount = 0;
        when(() => mockRepo.logSet(any(), any())).thenAnswer((
          invocation,
        ) async {
          callCount++;
          final set = invocation.positionalArguments[1] as LoggedSet;
          capturedClientIds.add(set.clientId);
          if (callCount == 1) {
            throw Exception('Timeout');
          }
          return set;
        });

        final controller = container.read(
          activeWorkoutControllerProvider.notifier,
        );
        await controller.start(testRoutine);

        // First call fails
        await controller.logSet();
        expect(capturedClientIds.length, 1);

        // Retry call succeeds and reuses the exact same client_id
        await controller.logSet();
        expect(capturedClientIds.length, 2);
        expect(capturedClientIds[0], capturedClientIds[1]);

        final state = container.read(activeWorkoutControllerProvider).value!;
        expect(state.exercises.first.logged.length, 1);
        expect(state.currentSet, 2);
        expect(state.error, isNull);
      },
    );

    test(
      'start fetches previous() in parallel, treats single failure as null, and calls active/start once',
      () async {
        const secondExercise = RoutineExercise(
          id: 're-2',
          exerciseId: 'ex-2',
          name: 'Incline Press',
          muscleGroup: MuscleGroup.chest,
          sortOrder: 2,
          targetSets: 3,
          targetRepsMin: 10,
          startWeightKg: 35.0,
        );
        const twoExerciseRoutine = Routine(
          id: 'rot-2',
          name: 'Push Day',
          exercises: [testExercise, secondExercise],
        );

        final prev1Completer = Completer<PreviousSets?>();
        final prev2Completer = Completer<PreviousSets?>();
        var prev2Called = false;

        when(() => mockRepo.active()).thenAnswer((_) async => null);
        when(
          () => mockRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'rot-2',
          ),
        ).thenAnswer(
          (_) async => WorkoutSession(
            id: 'sess-2',
            routineId: 'rot-2',
            startTime: DateTime(2026, 12, 12, 10, 0),
            status: 'in_progress',
            localDate: '2026-12-12',
          ),
        );
        when(
          () => mockRepo.previous('ex-1'),
        ).thenAnswer((_) => prev1Completer.future);
        when(() => mockRepo.previous('ex-2')).thenAnswer((_) {
          prev2Called = true;
          return prev2Completer.future;
        });

        final controller = container.read(
          activeWorkoutControllerProvider.notifier,
        );
        final startFuture = controller.start(twoExerciseRoutine);

        // Yield microtasks so active() and start() resolve and previous() calls start
        await Future<void>.delayed(Duration.zero);
        expect(prev2Called, isTrue);

        prev1Completer.completeError(Exception('history unavailable'));
        prev2Completer.complete(
          const PreviousSets(
            localDate: '2026-12-01',
            sets: [PreviousSetItem(setNumber: 1, reps: 10, weightKg: 35.0)],
          ),
        );

        await startFuture;

        verify(() => mockRepo.active()).called(1);
        verify(
          () => mockRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'rot-2',
          ),
        ).called(1);

        final state = container.read(activeWorkoutControllerProvider).value!;
        expect(state.exercises[0].previous, isNull);
        expect(state.exercises[1].previous?.sets.single.weightKg, 35.0);
      },
    );

    test('discard resets controller state to null', () async {
      when(() => mockRepo.active()).thenAnswer((_) async => null);
      when(
        () => mockRepo.start(
          clientId: any(named: 'clientId'),
          routineId: 'rot-1',
        ),
      ).thenAnswer((_) async => testSession);
      when(() => mockRepo.previous('ex-1')).thenAnswer((_) async => null);
      when(() => mockRepo.discard('sess-1')).thenAnswer((_) async {});

      final controller = container.read(
        activeWorkoutControllerProvider.notifier,
      );
      await controller.start(testRoutine);
      expect(container.read(activeWorkoutControllerProvider).value, isNotNull);

      await controller.discard();
      expect(container.read(activeWorkoutControllerProvider).value, isNull);
    });

    test(
      'start reuses client_id on retry for the same routine, drops it on success, discard, or another routine',
      () async {
        const routine2 = Routine(
          id: 'rot-2',
          name: 'Pull Day',
          exercises: [testExercise],
        );
        final startClientIds = <String>[];
        var shouldFail = true;

        when(() => mockRepo.active()).thenAnswer((_) async => null);
        when(() => mockRepo.previous('ex-1')).thenAnswer((_) async => null);
        when(
          () => mockRepo.start(
            clientId: any(named: 'clientId'),
            routineId: any(named: 'routineId'),
          ),
        ).thenAnswer((inv) async {
          startClientIds.add(inv.namedArguments[#clientId] as String);
          if (shouldFail) {
            throw Exception('timeout');
          }
          return WorkoutSession(
            id: 'sess-new',
            routineId: inv.namedArguments[#routineId] as String,
            startTime: DateTime(2026, 12, 14, 10, 0),
            status: 'in_progress',
            localDate: '2026-12-14',
          );
        });
        when(() => mockRepo.discard(any())).thenAnswer((_) async {});

        final controller = container.read(
          activeWorkoutControllerProvider.notifier,
        );

        // 1. First start fails -> retry reuses the same client_id
        await controller.start(testRoutine);
        expect(startClientIds.length, 1);

        shouldFail = false;
        await controller.retry();
        expect(startClientIds.length, 2);
        expect(startClientIds[1], startClientIds[0]);

        // 2. After success, discarding and starting same routine again uses a fresh client_id
        await controller.discard();
        await controller.start(testRoutine);
        expect(startClientIds.length, 3);
        expect(startClientIds[2], isNot(startClientIds[0]));

        // 3. Failed start followed by starting a DIFFERENT routine uses a fresh client_id
        await controller.discard();
        shouldFail = true;
        await controller.start(testRoutine);
        expect(startClientIds.length, 4);

        shouldFail = false;
        await controller.start(routine2);
        expect(startClientIds.length, 5);
        expect(startClientIds[4], isNot(startClientIds[3]));
      },
    );

    test(
      'logSet uses returned row (e.g. server-rounded weight) and clears pending client_id across workouts',
      () async {
        final loggedClientIds = <String>[];
        var failFirstLog = true;

        when(() => mockRepo.active()).thenAnswer((_) async => null);
        when(() => mockRepo.previous('ex-1')).thenAnswer((_) async => null);
        when(
          () => mockRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'rot-1',
          ),
        ).thenAnswer((_) async => testSession);
        when(() => mockRepo.discard('sess-1')).thenAnswer((_) async {});
        when(() => mockRepo.finish('sess-1')).thenAnswer(
          (_) async => FinishResult(
            session: testSession,
            setsLogged: 1,
            durationMinutes: 20,
            muscleGroups: const [MuscleGroup.chest],
          ),
        );
        when(() => mockRepo.logSet(any(), any())).thenAnswer((inv) async {
          final sent = inv.positionalArguments[1] as LoggedSet;
          loggedClientIds.add(sent.clientId);
          if (failFirstLog) {
            throw Exception('timeout');
          }
          // Simulate DB numeric(5,1) returning 62.3 for 62.25
          return LoggedSet(
            clientId: sent.clientId,
            exerciseId: sent.exerciseId,
            setNumber: sent.setNumber,
            reps: sent.reps,
            weightKg: sent.weightKg == 62.25 ? 62.3 : sent.weightKg,
            restSeconds: sent.restSeconds,
            completed: sent.completed,
          );
        });

        final controller = container.read(
          activeWorkoutControllerProvider.notifier,
        );
        await controller.start(testRoutine);

        // Fail a set in workout 1 (leaves pending client_id)
        await controller.logSet();
        expect(loggedClientIds.length, 1);

        // Discard workout 1 and start workout 2 -> must NOT reuse workout 1's failed client_id
        await controller.discard();
        await controller.start(testRoutine);
        failFirstLog = false;
        controller.setWeight(62.25);
        await controller.logSet();
        expect(loggedClientIds.length, 2);
        expect(loggedClientIds[1], isNot(loggedClientIds[0]));

        // State shows what server returned (62.3), not optimistic 62.25
        final stateAfter = container
            .read(activeWorkoutControllerProvider)
            .value!;
        expect(stateAfter.exercises.first.logged.single.weightKg, 62.3);

        // Fail another set, then finish() -> next workout must NOT reuse it
        failFirstLog = true;
        await controller.logSet();
        expect(loggedClientIds.length, 3);
        await controller.finish();

        await controller.start(testRoutine);
        failFirstLog = false;
        await controller.logSet();
        expect(loggedClientIds.length, 4);
        expect(loggedClientIds[3], isNot(loggedClientIds[2]));

        // Fail another set, then resume() -> must NOT reuse it
        failFirstLog = true;
        await controller.logSet();
        expect(loggedClientIds.length, 5);
        await controller.resume(testRoutine, testSession);
        failFirstLog = false;
        await controller.logSet();
        expect(loggedClientIds.length, 6);
        expect(loggedClientIds[5], isNot(loggedClientIds[4]));
      },
    );

    test('setWeight ignores NaN and infinity', () async {
      when(() => mockRepo.active()).thenAnswer((_) async => null);
      when(() => mockRepo.previous('ex-1')).thenAnswer((_) async => null);
      when(
        () => mockRepo.start(
          clientId: any(named: 'clientId'),
          routineId: 'rot-1',
        ),
      ).thenAnswer((_) async => testSession);

      final controller = container.read(
        activeWorkoutControllerProvider.notifier,
      );
      await controller.start(testRoutine);
      controller.setWeight(60.0);

      for (final bad in const [
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        controller.setWeight(bad);
        expect(
          container.read(activeWorkoutControllerProvider).value!.weightKg,
          60.0,
        );
      }
    });
  });
}
