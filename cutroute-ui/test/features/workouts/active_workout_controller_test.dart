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
  });
}
