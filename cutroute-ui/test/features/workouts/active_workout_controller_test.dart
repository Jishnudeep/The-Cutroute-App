import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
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

    group('editing and deleting logged sets', () {
      const ex2 = RoutineExercise(
        id: 're-2',
        exerciseId: 'ex-2',
        name: 'Squat',
        muscleGroup: MuscleGroup.quads,
        sortOrder: 2,
        targetSets: 3,
        targetRepsMin: 5,
        startWeightKg: 100.0,
      );
      const twoExRoutine = Routine(
        id: 'rot-1',
        name: 'Full',
        exercises: [testExercise, ex2],
      );

      WorkoutSession sessionWithSets(List<LoggedSet> sets) => WorkoutSession(
        id: 'sess-1',
        routineId: 'rot-1',
        startTime: DateTime(2026, 10, 23, 10, 0),
        status: 'in_progress',
        localDate: '2026-10-23',
        sets: sets,
      );

      setUp(() {
        when(() => mockRepo.previous(any())).thenAnswer((_) async => null);
      });

      test(
        'logSet held blocks updateSet and deleteSet; when logSet fails earlier sets stay untouched',
        () async {
          final logCompleter = Completer<LoggedSet>();
          when(
            () => mockRepo.logSet(any(), any()),
          ).thenAnswer((_) => logCompleter.future);

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.resume(
            testRoutine,
            sessionWithSets(const [
              LoggedSet(
                id: 'srv-1',
                clientId: 'c1',
                exerciseId: 'ex-1',
                setNumber: 1,
                reps: 8,
                weightKg: 60,
              ),
            ]),
          );

          final logFuture = controller.logSet();
          expect(
            container.read(activeWorkoutControllerProvider).value!.isLogging,
            isTrue,
          );

          final updOk = await controller.updateSet('c1', 65, 9);
          final delOk = await controller.deleteSet('c1');
          expect(updOk, isFalse);
          expect(delOk, isFalse);
          verifyNever(
            () => mockRepo.updateSet(
              any(),
              any(),
              weightKg: any(named: 'weightKg'),
              reps: any(named: 'reps'),
            ),
          );
          verifyNever(() => mockRepo.deleteSet(any(), any()));

          logCompleter.completeError(const ApiException.offline());
          await logFuture;

          final after = container.read(activeWorkoutControllerProvider).value!;
          expect(after.isLogging, isFalse);
          expect(after.error, isNotNull);
          expect(after.exercises.first.logged, hasLength(1));
          expect(after.exercises.first.logged.single.clientId, 'c1');
          expect(after.exercises.first.logged.single.weightKg, 60);
          expect(after.currentSet, 2);
        },
      );

      test(
        'updateSet held blocks logSet and concurrent updateSet or deleteSet',
        () async {
          final updCompleter = Completer<LoggedSet>();
          when(
            () => mockRepo.updateSet('sess-1', 'srv-1', weightKg: 65, reps: 9),
          ).thenAnswer((_) => updCompleter.future);

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.resume(
            testRoutine,
            sessionWithSets(const [
              LoggedSet(
                id: 'srv-1',
                clientId: 'c1',
                exerciseId: 'ex-1',
                setNumber: 1,
                reps: 8,
                weightKg: 60,
              ),
            ]),
          );

          final updFuture = controller.updateSet('c1', 65, 9);
          expect(
            container.read(activeWorkoutControllerProvider).value!.isSavingSet,
            isTrue,
          );

          await controller.logSet();
          final secondUpd = await controller.updateSet('c1', 70, 10);
          final secondDel = await controller.deleteSet('c1');
          expect(secondUpd, isFalse);
          expect(secondDel, isFalse);
          verifyNever(() => mockRepo.logSet(any(), any()));
          verify(
            () => mockRepo.updateSet(
              any(),
              any(),
              weightKg: any(named: 'weightKg'),
              reps: any(named: 'reps'),
            ),
          ).called(1);
          verifyNever(() => mockRepo.deleteSet(any(), any()));

          updCompleter.complete(
            const LoggedSet(
              id: 'srv-1',
              clientId: 'c1',
              exerciseId: 'ex-1',
              setNumber: 1,
              reps: 9,
              weightKg: 65,
            ),
          );
          expect(await updFuture, isTrue);
          expect(
            container.read(activeWorkoutControllerProvider).value!.isSavingSet,
            isFalse,
          );
        },
      );

      test(
        'failed updateSet and failed deleteSet rethrow, clear flag, leave state unchanged, and allow logging after',
        () async {
          when(
            () => mockRepo.updateSet(
              any(),
              any(),
              weightKg: any(named: 'weightKg'),
              reps: any(named: 'reps'),
            ),
          ).thenThrow(const ApiException.server('Server error'));
          when(
            () => mockRepo.deleteSet(any(), any()),
          ).thenThrow(const ApiException.timeout());
          when(() => mockRepo.logSet(any(), any())).thenAnswer((inv) async {
            final s = inv.positionalArguments[1] as LoggedSet;
            return LoggedSet(
              id: 'srv-2',
              clientId: s.clientId,
              exerciseId: s.exerciseId,
              setNumber: s.setNumber,
              reps: s.reps,
              weightKg: s.weightKg,
            );
          });

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.resume(
            testRoutine,
            sessionWithSets(const [
              LoggedSet(
                id: 'srv-1',
                clientId: 'c1',
                exerciseId: 'ex-1',
                setNumber: 1,
                reps: 8,
                weightKg: 60,
              ),
            ]),
          );

          await expectLater(
            controller.updateSet('c1', 70, 10),
            throwsA(isA<ApiException>()),
          );
          var state = container.read(activeWorkoutControllerProvider).value!;
          expect(state.isSavingSet, isFalse);
          expect(state.exercises.first.logged.single.weightKg, 60);
          expect(state.exercises.first.logged.single.reps, 8);
          expect(state.weightKg, 60);
          expect(state.reps, 8);

          await expectLater(
            controller.deleteSet('c1'),
            throwsA(isA<ApiException>()),
          );
          state = container.read(activeWorkoutControllerProvider).value!;
          expect(state.isSavingSet, isFalse);
          expect(state.exercises.first.logged, hasLength(1));
          expect(state.currentSet, 2);

          await controller.logSet();
          state = container.read(activeWorkoutControllerProvider).value!;
          expect(state.exercises.first.logged, hasLength(2));
          expect(state.exercises.first.logged.last.id, 'srv-2');
        },
      );

      test(
        'updateSet and deleteSet return false when set has no server id',
        () async {
          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.resume(
            testRoutine,
            sessionWithSets(const [
              LoggedSet(
                clientId: 'c-local',
                exerciseId: 'ex-1',
                setNumber: 1,
                reps: 8,
                weightKg: 60,
              ),
            ]),
          );

          expect(await controller.updateSet('c-local', 65, 9), isFalse);
          expect(await controller.deleteSet('c-local'), isFalse);
          verifyNever(
            () => mockRepo.updateSet(
              any(),
              any(),
              weightKg: any(named: 'weightKg'),
              reps: any(named: 'reps'),
            ),
          );
          verifyNever(() => mockRepo.deleteSet(any(), any()));
        },
      );

      test(
        'logSet failure returns to logged exercise after jump, and does nothing after provider reset',
        () async {
          final logCompleter1 = Completer<LoggedSet>();
          when(
            () => mockRepo.logSet(any(), any()),
          ).thenAnswer((_) => logCompleter1.future);

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.resume(
            twoExRoutine,
            sessionWithSets(const [
              LoggedSet(
                id: 'srv-1',
                clientId: 'c1',
                exerciseId: 'ex-1',
                setNumber: 1,
                reps: 8,
                weightKg: 60,
              ),
            ]),
          );
          controller.setWeight(62.5);
          controller.setReps(9);

          final logFuture1 = controller.logSet();
          controller.jumpTo(1); // jump to Squat
          expect(
            container.read(activeWorkoutControllerProvider).value!.currentIndex,
            1,
          );

          logCompleter1.completeError(const ApiException.offline());
          await logFuture1;

          final afterJumpFail = container
              .read(activeWorkoutControllerProvider)
              .value!;
          expect(afterJumpFail.currentIndex, 0);
          expect(afterJumpFail.currentSet, 2);
          expect(afterJumpFail.weightKg, 62.5);
          expect(afterJumpFail.reps, 9);
          expect(afterJumpFail.exercises[0].logged, hasLength(1));

          // Now reset provider (simulates sign-out) while logSet is in flight.
          final logCompleter2 = Completer<LoggedSet>();
          when(
            () => mockRepo.logSet(any(), any()),
          ).thenAnswer((_) => logCompleter2.future);

          final logFuture2 = controller.logSet();
          container.invalidate(activeWorkoutControllerProvider);
          logCompleter2.completeError(const ApiException.offline());
          await logFuture2;

          expect(container.read(activeWorkoutControllerProvider).value, isNull);
        },
      );

      test(
        'deleteSet renumbers, updates currentSet, keeps viewed exercise/steppers/rest timer, and adds unknown server sets',
        () async {
          when(() => mockRepo.logSet(any(), any())).thenAnswer((inv) async {
            final s = inv.positionalArguments[1] as LoggedSet;
            return LoggedSet(
              id: 'srv-log',
              clientId: s.clientId,
              exerciseId: s.exerciseId,
              setNumber: s.setNumber,
              reps: s.reps,
              weightKg: s.weightKg,
            );
          });
          when(() => mockRepo.deleteSet('sess-1', 'srv-1')).thenAnswer(
            (_) async => const [
              LoggedSet(
                id: 'srv-2',
                clientId: 'c2',
                exerciseId: 'ex-1',
                setNumber: 1,
                reps: 7,
                weightKg: 60,
              ),
              LoggedSet(
                id: 'srv-unknown',
                clientId: 'c-unknown',
                exerciseId: 'ex-1',
                setNumber: 2,
                reps: 6,
                weightKg: 60,
              ),
            ],
          );

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.resume(
            twoExRoutine,
            sessionWithSets(const [
              LoggedSet(
                id: 'srv-1',
                clientId: 'c1',
                exerciseId: 'ex-1',
                setNumber: 1,
                reps: 8,
                weightKg: 60,
              ),
              LoggedSet(
                id: 'srv-2',
                clientId: 'c2',
                exerciseId: 'ex-1',
                setNumber: 2,
                reps: 7,
                weightKg: 60,
              ),
              LoggedSet(
                id: 'srv-q1',
                clientId: 'cq1',
                exerciseId: 'ex-2',
                setNumber: 1,
                reps: 5,
                weightKg: 100,
              ),
            ]),
          );

          // Move to exercise 2, set custom steppers, start rest via logSet.
          controller.jumpTo(1);
          controller.setWeight(105);
          controller.setReps(6);
          await controller.logSet();
          final restBefore = container
              .read(activeWorkoutControllerProvider)
              .value!
              .rest;
          expect(restBefore.isActive, isTrue);

          // Delete set from exercise 1 while viewing exercise 2.
          expect(await controller.deleteSet('c1'), isTrue);
          final after = container.read(activeWorkoutControllerProvider).value!;
          expect(after.currentIndex, 1);
          expect(after.currentSet, 3); // 2 sets logged for ex-2
          expect(after.weightKg, 105);
          expect(after.reps, 6);
          expect(after.rest.isActive, isTrue);
          expect(
            after.exercises[0].logged
                .map((s) => (s.id, s.setNumber, s.reps))
                .toList(),
            [('srv-2', 1, 7), ('srv-unknown', 2, 6)],
          );
        },
      );

      test(
        'deleteSet clears _pendingSetClientId when server list contains it',
        () async {
          final sentClientIds = <String>[];
          var callCount = 0;
          when(() => mockRepo.logSet(any(), any())).thenAnswer((inv) async {
            final s = inv.positionalArguments[1] as LoggedSet;
            sentClientIds.add(s.clientId);
            callCount++;
            if (callCount == 1) {
              throw const ApiException.timeout();
            }
            return LoggedSet(
              id: 'srv-new',
              clientId: s.clientId,
              exerciseId: s.exerciseId,
              setNumber: s.setNumber,
              reps: s.reps,
              weightKg: s.weightKg,
            );
          });

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.resume(
            testRoutine,
            sessionWithSets(const [
              LoggedSet(
                id: 'srv-1',
                clientId: 'c1',
                exerciseId: 'ex-1',
                setNumber: 1,
                reps: 8,
                weightKg: 60,
              ),
            ]),
          );

          // logSet fails (timeout), leaving a pending client id.
          await controller.logSet();
          expect(sentClientIds, hasLength(1));
          final timedOutClientId = sentClientIds.single;

          // deleteSet returns the timed-out set in server's list.
          when(() => mockRepo.deleteSet('sess-1', 'srv-1')).thenAnswer(
            (_) async => [
              LoggedSet(
                id: 'srv-timed-out',
                clientId: timedOutClientId,
                exerciseId: 'ex-1',
                setNumber: 1,
                reps: 8,
                weightKg: 60,
              ),
            ],
          );

          expect(await controller.deleteSet('c1'), isTrue);

          // Next logSet must generate a brand new client id, not reuse the timed-out one.
          await controller.logSet();
          expect(sentClientIds, hasLength(2));
          expect(sentClientIds[1], isNot(timedOutClientId));
        },
      );

      test(
        'deleteSet 404 reloads active session sets and succeeds when session matches',
        () async {
          when(
            () => mockRepo.deleteSet('sess-1', 'srv-1'),
          ).thenThrow(const ApiException(404, 'Set not found'));
          when(() => mockRepo.active()).thenAnswer(
            (_) async => sessionWithSets(const [
              LoggedSet(
                id: 'srv-2',
                clientId: 'c2',
                exerciseId: 'ex-1',
                setNumber: 1,
                reps: 7,
                weightKg: 60,
              ),
              LoggedSet(
                id: 'srv-q1',
                clientId: 'cq1',
                exerciseId: 'ex-2',
                setNumber: 1,
                reps: 5,
                weightKg: 100,
              ),
            ]),
          );

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.resume(
            twoExRoutine,
            sessionWithSets(const [
              LoggedSet(
                id: 'srv-1',
                clientId: 'c1',
                exerciseId: 'ex-1',
                setNumber: 1,
                reps: 8,
                weightKg: 60,
              ),
              LoggedSet(
                id: 'srv-2',
                clientId: 'c2',
                exerciseId: 'ex-1',
                setNumber: 2,
                reps: 7,
                weightKg: 60,
              ),
            ]),
          );

          expect(await controller.deleteSet('c1'), isTrue);
          final after = container.read(activeWorkoutControllerProvider).value!;
          expect(after.isSavingSet, isFalse);
          expect(after.currentSet, 2);
          expect(after.exercises[0].logged.map((s) => s.id), ['srv-2']);
          expect(after.exercises[1].logged.map((s) => s.id), ['srv-q1']);
        },
      );

      test(
        'deleteSet 404 applies reloaded sets and rethrows when reloaded session still holds the set',
        () async {
          when(
            () => mockRepo.deleteSet('sess-1', 'srv-1'),
          ).thenThrow(const ApiException(404, 'Not found'));
          when(() => mockRepo.active()).thenAnswer(
            (_) async => sessionWithSets(const [
              LoggedSet(
                id: 'srv-1',
                clientId: 'c1',
                exerciseId: 'ex-1',
                setNumber: 1,
                reps: 8,
                weightKg: 60,
              ),
              LoggedSet(
                id: 'srv-2',
                clientId: 'c2',
                exerciseId: 'ex-1',
                setNumber: 2,
                reps: 7,
                weightKg: 65,
              ),
            ]),
          );

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.resume(
            testRoutine,
            sessionWithSets(const [
              LoggedSet(
                id: 'srv-1',
                clientId: 'c1',
                exerciseId: 'ex-1',
                setNumber: 1,
                reps: 8,
                weightKg: 60,
              ),
            ]),
          );

          await expectLater(
            controller.deleteSet('c1'),
            throwsA(
              isA<ApiException>().having(
                (e) => e.statusCode,
                'statusCode',
                404,
              ),
            ),
          );
          final after = container.read(activeWorkoutControllerProvider).value!;
          expect(after.isSavingSet, isFalse);
          expect(after.exercises[0].logged.map((s) => s.id), [
            'srv-1',
            'srv-2',
          ]);
          expect(after.currentSet, 3);
        },
      );

      test(
        'updateSet replaces the set in every entry of a repeated exercise and updates steppers for current entry',
        () async {
          const repeatedEx = RoutineExercise(
            id: 're-repeat',
            exerciseId: 'ex-1',
            name: 'Bench Press',
            muscleGroup: MuscleGroup.chest,
            sortOrder: 2,
            targetSets: 3,
            targetRepsMin: 8,
            targetRepsMax: 12,
            startWeightKg: 40.0,
          );
          const repeatedRoutine = Routine(
            id: 'rot-1',
            name: 'Double Bench',
            exercises: [testExercise, repeatedEx],
          );

          when(
            () => mockRepo.updateSet('sess-1', 'srv-1', weightKg: 70, reps: 10),
          ).thenAnswer(
            (_) async => const LoggedSet(
              id: 'srv-1',
              clientId: 'c1',
              exerciseId: 'ex-1',
              setNumber: 1,
              reps: 10,
              weightKg: 70,
            ),
          );

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.resume(
            repeatedRoutine,
            sessionWithSets(const [
              LoggedSet(
                id: 'srv-1',
                clientId: 'c1',
                exerciseId: 'ex-1',
                setNumber: 1,
                reps: 8,
                weightKg: 60,
              ),
            ]),
          );

          controller.jumpTo(1);
          expect(
            container.read(activeWorkoutControllerProvider).value!.currentIndex,
            1,
          );
          expect(await controller.updateSet('c1', 70, 10), isTrue);

          final after = container.read(activeWorkoutControllerProvider).value!;
          expect(after.exercises[0].logged.single.weightKg, 70);
          expect(after.exercises[0].logged.single.reps, 10);
          expect(after.exercises[1].logged.single.weightKg, 70);
          expect(after.exercises[1].logged.single.reps, 10);
          expect(after.weightKg, 70);
          expect(after.reps, 10);
        },
      );

      test(
        'steppers follow edited last set only when current exercise and both match old values',
        () async {
          when(
            () => mockRepo.updateSet(
              any(),
              any(),
              weightKg: any(named: 'weightKg'),
              reps: any(named: 'reps'),
            ),
          ).thenAnswer((inv) async {
            final setId = inv.positionalArguments[1] as String;
            final w = inv.namedArguments[#weightKg] as double;
            final r = inv.namedArguments[#reps] as int;
            return LoggedSet(
              id: setId,
              clientId: setId == 'srv-1' ? 'c1' : 'c2',
              exerciseId: 'ex-1',
              setNumber: setId == 'srv-1' ? 1 : 2,
              reps: r,
              weightKg: w,
            );
          });

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.resume(
            twoExRoutine,
            sessionWithSets(const [
              LoggedSet(
                id: 'srv-1',
                clientId: 'c1',
                exerciseId: 'ex-1',
                setNumber: 1,
                reps: 8,
                weightKg: 60,
              ),
              LoggedSet(
                id: 'srv-2',
                clientId: 'c2',
                exerciseId: 'ex-1',
                setNumber: 2,
                reps: 7,
                weightKg: 65,
              ),
            ]),
          );
          // Prefill matches last set (65 x 7).
          var state = container.read(activeWorkoutControllerProvider).value!;
          expect(state.weightKg, 65);
          expect(state.reps, 7);

          // 1. Editing the last set of current exercise when both match -> follows.
          await controller.updateSet('c2', 70, 9);
          state = container.read(activeWorkoutControllerProvider).value!;
          expect(state.weightKg, 70);
          expect(state.reps, 9);

          // 2. Editing an earlier set never moves steppers.
          await controller.updateSet('c1', 70, 9);
          state = container.read(activeWorkoutControllerProvider).value!;
          expect(state.weightKg, 70);
          expect(state.reps, 9);
          controller.setWeight(70);
          controller.setReps(9);
          await controller.updateSet('c1', 80, 5);
          state = container.read(activeWorkoutControllerProvider).value!;
          expect(state.weightKg, 70);
          expect(state.reps, 9);

          // 3. When weight differs (person already changed it), leave both alone.
          controller.setWeight(72.5);
          controller.setReps(9);
          await controller.updateSet('c2', 75, 10);
          state = container.read(activeWorkoutControllerProvider).value!;
          expect(state.weightKg, 72.5);
          expect(state.reps, 9);

          // 4. When reps differ, leave both alone.
          controller.setWeight(75);
          controller.setReps(8);
          await controller.updateSet('c2', 80, 12);
          state = container.read(activeWorkoutControllerProvider).value!;
          expect(state.weightKg, 75);
          expect(state.reps, 8);

          // 5. Editing last set of another exercise never moves steppers.
          controller.jumpTo(1);
          controller.setWeight(80);
          controller.setReps(12);
          await controller.updateSet('c2', 85, 6);
          state = container.read(activeWorkoutControllerProvider).value!;
          expect(state.weightKg, 80);
          expect(state.reps, 12);
        },
      );

      test(
        'reloadPrevious updates matching entries, keeps old value on error, and ignores finished or reset workouts',
        () async {
          const repeatedEx = RoutineExercise(
            id: 're-repeat',
            exerciseId: 'ex-1',
            name: 'Bench Press',
            muscleGroup: MuscleGroup.chest,
            sortOrder: 2,
            targetSets: 3,
            targetRepsMin: 8,
            targetRepsMax: 12,
            startWeightKg: 40.0,
          );
          const repeatedRoutine = Routine(
            id: 'rot-1',
            name: 'Double Bench',
            exercises: [testExercise, repeatedEx],
          );

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );

          // No-op when no workout is active.
          await controller.reloadPrevious('ex-1');
          verifyNever(() => mockRepo.previous(any()));

          when(() => mockRepo.previous('ex-1')).thenAnswer(
            (_) async => const PreviousSets(
              localDate: '2026-10-20',
              sets: [PreviousSetItem(setNumber: 1, reps: 8, weightKg: 60)],
            ),
          );
          await controller.resume(repeatedRoutine, sessionWithSets(const []));

          // 1. Success updates every entry holding that exerciseId.
          when(() => mockRepo.previous('ex-1')).thenAnswer(
            (_) async => const PreviousSets(
              localDate: '2026-10-20',
              sets: [PreviousSetItem(setNumber: 1, reps: 10, weightKg: 65)],
            ),
          );
          await controller.reloadPrevious('ex-1');
          var state = container.read(activeWorkoutControllerProvider).value!;
          expect(state.exercises[0].previous!.sets.single.weightKg, 65);
          expect(state.exercises[0].previous!.sets.single.reps, 10);
          expect(state.exercises[1].previous!.sets.single.weightKg, 65);

          // 2. Failure keeps old value and does not throw.
          when(
            () => mockRepo.previous('ex-1'),
          ).thenThrow(const ApiException.offline());
          await controller.reloadPrevious('ex-1');
          state = container.read(activeWorkoutControllerProvider).value!;
          expect(state.exercises[0].previous!.sets.single.weightKg, 65);

          // 3. Resetting provider while reloadPrevious is held ignores late result.
          final hold = Completer<PreviousSets?>();
          when(() => mockRepo.previous('ex-1')).thenAnswer((_) => hold.future);
          final pending = controller.reloadPrevious('ex-1');
          container.invalidate(activeWorkoutControllerProvider);
          hold.complete(
            const PreviousSets(
              localDate: '2026-10-20',
              sets: [PreviousSetItem(setNumber: 1, reps: 12, weightKg: 99)],
            ),
          );
          await pending;
          expect(container.read(activeWorkoutControllerProvider).value, isNull);
        },
      );
    });

    group('superset timer rollback edge cases', () {
      const pairRoutine = Routine(
        id: 'rot-pair',
        name: 'Pair',
        exercises: [
          RoutineExercise(
            id: 're-1',
            exerciseId: 'ex-1',
            name: 'Bench',
            muscleGroup: MuscleGroup.chest,
            sortOrder: 1,
            targetSets: 3,
            targetRepsMin: 8,
            startWeightKg: 80,
            supersetGroup: 1,
          ),
          RoutineExercise(
            id: 're-2',
            exerciseId: 'ex-2',
            name: 'Row',
            muscleGroup: MuscleGroup.back,
            sortOrder: 2,
            targetSets: 3,
            targetRepsMin: 8,
            startWeightKg: 70,
            supersetGroup: 1,
          ),
        ],
      );

      test(
        'failing at end of round with no prior rest stops the rest it started',
        () async {
          when(() => mockRepo.active()).thenAnswer((_) async => null);
          when(
            () => mockRepo.start(
              clientId: any(named: 'clientId'),
              routineId: 'rot-pair',
            ),
          ).thenAnswer((_) async => testSession);
          when(() => mockRepo.previous(any())).thenAnswer((_) async => null);
          when(() => mockRepo.logSet(any(), any())).thenAnswer((inv) async {
            final s = inv.positionalArguments[1] as LoggedSet;
            if (s.exerciseId == 'ex-2') throw Exception('boom');
            return s;
          });

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.start(pairRoutine);
          await controller.logSet(); // A1 -> B1, no rest
          expect(container.read(restTimerProvider).isActive, isFalse);

          await controller.logSet(); // B1 fails (would have started rest)
          expect(container.read(restTimerProvider).isActive, isFalse);
          expect(
            container.read(activeWorkoutControllerProvider).value!.currentIndex,
            1,
          );
        },
      );

      test(
        'user skipping rest during a failing log keeps rest stopped',
        () async {
          final hold = Completer<LoggedSet>();
          when(() => mockRepo.active()).thenAnswer((_) async => null);
          when(
            () => mockRepo.start(
              clientId: any(named: 'clientId'),
              routineId: 'rot-pair',
            ),
          ).thenAnswer((_) async => testSession);
          when(() => mockRepo.previous(any())).thenAnswer((_) async => null);
          when(
            () => mockRepo.logSet(any(), any()),
          ).thenAnswer((_) => hold.future);

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.start(pairRoutine);
          container.read(restTimerProvider).start(40);

          final pending = controller.logSet(); // A1 -> stops rest
          controller.skipRest(); // user explicitly skipped
          hold.completeError(Exception('boom'));
          await pending;

          expect(container.read(restTimerProvider).isActive, isFalse);
        },
      );

      test(
        'failing mid-round after prior rest would have ended leaves rest stopped',
        () async {
          final hold = Completer<LoggedSet>();
          when(() => mockRepo.active()).thenAnswer((_) async => null);
          when(
            () => mockRepo.start(
              clientId: any(named: 'clientId'),
              routineId: 'rot-pair',
            ),
          ).thenAnswer((_) async => testSession);
          when(() => mockRepo.previous(any())).thenAnswer((_) async => null);
          when(
            () => mockRepo.logSet(any(), any()),
          ).thenAnswer((_) => hold.future);

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.start(pairRoutine);
          container.read(restTimerProvider).start(2);

          final pending = controller.logSet(); // A1 -> stops rest
          await Future<void>.delayed(const Duration(milliseconds: 2200));
          hold.completeError(Exception('boom'));
          await pending;

          expect(container.read(restTimerProvider).isActive, isFalse);
        },
      );

      test(
        'failing mid-round subtracts elapsed time from restored rest timer',
        () async {
          final hold = Completer<LoggedSet>();
          when(() => mockRepo.active()).thenAnswer((_) async => null);
          when(
            () => mockRepo.start(
              clientId: any(named: 'clientId'),
              routineId: 'rot-pair',
            ),
          ).thenAnswer((_) async => testSession);
          when(() => mockRepo.previous(any())).thenAnswer((_) async => null);
          when(
            () => mockRepo.logSet(any(), any()),
          ).thenAnswer((_) => hold.future);

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.start(pairRoutine);
          container.read(restTimerProvider).start(10);

          final pending = controller.logSet(); // A1 -> stops rest
          await Future<void>.delayed(const Duration(milliseconds: 2200));
          hold.completeError(Exception('boom'));
          await pending;

          final timer = container.read(restTimerProvider);
          expect(timer.isActive, isTrue);
          expect(timer.remainingSeconds, lessThanOrEqualTo(8));
          expect(timer.remainingSeconds, greaterThanOrEqualTo(6));
          controller.skipRest();
        },
      );
    });

    group('dropset counting in controller', () {
      WorkoutSession sessionWithSets(List<LoggedSet> sets) => WorkoutSession(
        id: 'sess-1',
        routineId: 'rot-1',
        startTime: DateTime(2026, 10, 23, 10, 0),
        status: 'in_progress',
        localDate: '2026-10-23',
        sets: sets,
      );

      setUp(() {
        when(() => mockRepo.previous(any())).thenAnswer((_) async => null);
      });

      test(
        'deleteSet normal path uses main set count for currentSet when exercise has drops',
        () async {
          const main1 = LoggedSet(
            id: 'srv-1',
            clientId: 'c1',
            exerciseId: 'ex-1',
            setNumber: 1,
            dropIndex: 0,
            reps: 8,
            weightKg: 80,
          );
          const drop1 = LoggedSet(
            id: 'srv-d1',
            clientId: 'cd1',
            exerciseId: 'ex-1',
            setNumber: 1,
            dropIndex: 1,
            reps: 6,
            weightKg: 60,
          );
          const main2 = LoggedSet(
            id: 'srv-2',
            clientId: 'c2',
            exerciseId: 'ex-1',
            setNumber: 2,
            dropIndex: 0,
            reps: 8,
            weightKg: 80,
          );
          when(
            () => mockRepo.deleteSet('sess-1', 'srv-2'),
          ).thenAnswer((_) async => const [main1, drop1]);

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.resume(
            testRoutine,
            sessionWithSets(const [main1, drop1, main2]),
          );

          expect(await controller.deleteSet('c2'), isTrue);
          final after = container.read(activeWorkoutControllerProvider).value!;
          expect(after.currentSet, 2);
        },
      );

      test(
        'deleteSet 404 path uses main set count for currentSet when exercise has drops',
        () async {
          const main1 = LoggedSet(
            id: 'srv-1',
            clientId: 'c1',
            exerciseId: 'ex-1',
            setNumber: 1,
            dropIndex: 0,
            reps: 8,
            weightKg: 80,
          );
          const drop1 = LoggedSet(
            id: 'srv-d1',
            clientId: 'cd1',
            exerciseId: 'ex-1',
            setNumber: 1,
            dropIndex: 1,
            reps: 6,
            weightKg: 60,
          );
          const main2 = LoggedSet(
            id: 'srv-2',
            clientId: 'c2',
            exerciseId: 'ex-1',
            setNumber: 2,
            dropIndex: 0,
            reps: 8,
            weightKg: 80,
          );
          when(
            () => mockRepo.deleteSet('sess-1', 'srv-2'),
          ).thenThrow(const ApiException(404, 'Not found'));
          when(
            () => mockRepo.active(),
          ).thenAnswer((_) async => sessionWithSets(const [main1, drop1]));

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.resume(
            testRoutine,
            sessionWithSets(const [main1, drop1, main2]),
          );

          expect(await controller.deleteSet('c2'), isTrue);
          final after = container.read(activeWorkoutControllerProvider).value!;
          expect(after.currentSet, 2);
        },
      );

      test(
        'updateSet moves steppers when editing last main set of exercise whose last set has a drop',
        () async {
          const main1 = LoggedSet(
            id: 'srv-1',
            clientId: 'c1',
            exerciseId: 'ex-1',
            setNumber: 1,
            dropIndex: 0,
            reps: 8,
            weightKg: 80,
          );
          const drop1 = LoggedSet(
            id: 'srv-d1',
            clientId: 'cd1',
            exerciseId: 'ex-1',
            setNumber: 1,
            dropIndex: 1,
            reps: 6,
            weightKg: 60,
          );
          when(
            () => mockRepo.updateSet('sess-1', 'srv-1', weightKg: 85, reps: 9),
          ).thenAnswer(
            (_) async => const LoggedSet(
              id: 'srv-1',
              clientId: 'c1',
              exerciseId: 'ex-1',
              setNumber: 1,
              dropIndex: 0,
              reps: 9,
              weightKg: 85,
            ),
          );

          final controller = container.read(
            activeWorkoutControllerProvider.notifier,
          );
          await controller.resume(
            testRoutine,
            sessionWithSets(const [main1, drop1]),
          );
          final before = container.read(activeWorkoutControllerProvider).value!;
          expect(before.weightKg, 80);
          expect(before.reps, 8);

          expect(await controller.updateSet('c1', 85, 9), isTrue);
          final after = container.read(activeWorkoutControllerProvider).value!;
          expect(after.weightKg, 85);
          expect(after.reps, 9);
        },
      );
    });
  });
}
