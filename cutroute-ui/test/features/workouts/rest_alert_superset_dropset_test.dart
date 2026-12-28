import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/rest_alert.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import '../../test_utils/fake_lift_repository.dart';
import '../../test_utils/fake_rest_alert.dart';

class _MockWorkoutRepo extends Mock implements WorkoutRepository {}

class _FakeLoggedSet extends Fake implements LoggedSet {}

const _pairRoutine = Routine(
  id: 'r-pair',
  name: 'Pair',
  exercises: [
    RoutineExercise(
      id: 're-1',
      exerciseId: 'ex-1',
      name: 'Bench Press',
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
      name: 'Barbell Row',
      muscleGroup: MuscleGroup.back,
      sortOrder: 2,
      targetSets: 3,
      targetRepsMin: 8,
      startWeightKg: 70,
      supersetGroup: 1,
    ),
  ],
);

final _session = WorkoutSession(
  id: 's-1',
  routineId: 'r-pair',
  startTime: DateTime(2026, 12, 28, 10, 0),
  status: 'in_progress',
  localDate: '2026-12-28',
  sets: const [],
);

/// The rest alert must follow the rest timer through supersets and dropsets:
/// a pending alert exists only while a rest is running.
void main() {
  setUpAll(() => registerFallbackValue(_FakeLoggedSet()));

  late _MockWorkoutRepo repo;
  late FakeRestAlert alert;
  late ProviderContainer container;
  late ActiveWorkoutController controller;
  late bool failNextLog;

  setUp(() async {
    repo = _MockWorkoutRepo();
    alert = FakeRestAlert();
    failNextLog = false;
    when(() => repo.active()).thenAnswer((_) async => null);
    when(() => repo.previous(any())).thenAnswer((_) async => null);
    when(
      () => repo.start(
        clientId: any(named: 'clientId'),
        routineId: 'r-pair',
      ),
    ).thenAnswer((_) async => _session);
    when(() => repo.logSet('s-1', any())).thenAnswer((inv) async {
      if (failNextLog) {
        failNextLog = false;
        throw const ApiException.offline();
      }
      return inv.positionalArguments[1] as LoggedSet;
    });
    container = ProviderContainer(
      overrides: [
        workoutRepositoryProvider.overrideWithValue(repo),
        restAlertProvider.overrideWithValue(alert),
        liftRepositoryProvider.overrideWithValue(const EmptyLiftRepository()),
      ],
    );
    addTearDown(container.dispose);
    controller = container.read(activeWorkoutControllerProvider.notifier);
    await controller.start(_pairRoutine);
    alert.reset();
  });

  bool restIsActive() => container.read(restTimerProvider).isActive;

  int secondsUntil(DateTime endsAt) =>
      endsAt.difference(DateTime.now()).inSeconds;

  Future<void> logFullRound() async {
    await controller.logSet();
    await controller.logSet();
  }

  test('a superset schedules the alert only when the round ends', () async {
    await controller.logSet();
    expect(alert.scheduled, isEmpty);
    expect(restIsActive(), isFalse);

    await controller.logSet();
    expect(alert.scheduled, hasLength(1));
    expect(alert.calls.last, 'schedule');
    expect(restIsActive(), isTrue);
  });

  test('starting the next round during rest cancels the alert', () async {
    await logFullRound();
    alert.reset();

    await controller.logSet();
    expect(alert.calls, ['cancel']);
    expect(restIsActive(), isFalse);
  });

  test('a mid-round set that fails to save puts the alert back', () async {
    await logFullRound();
    alert.reset();
    failNextLog = true;

    await controller.logSet();
    expect(alert.calls, ['cancel', 'schedule']);
    expect(secondsUntil(alert.scheduled.single), inInclusiveRange(50, 60));
    expect(restIsActive(), isTrue);
  });

  test(
    'setting up a drop cancels the alert, backing out restores it',
    () async {
      await logFullRound();
      container.read(restTimerProvider).start(30);
      alert.reset();

      controller.startDrop();
      expect(alert.calls, ['cancel']);
      expect(restIsActive(), isFalse);

      controller.cancelDrop();
      expect(alert.calls, ['cancel', 'schedule']);
      // The seconds that were left, not a fresh 60.
      expect(secondsUntil(alert.scheduled.single), inInclusiveRange(20, 30));
    },
  );

  test(
    'backing out of a drop with no rest running schedules nothing',
    () async {
      await logFullRound();
      controller.skipRest();
      alert.reset();

      controller.startDrop();
      controller.cancelDrop();
      expect(alert.scheduled, isEmpty);
      expect(restIsActive(), isFalse);
    },
  );

  test('a drop that ends the round schedules a new full rest', () async {
    await logFullRound();
    controller.startDrop();
    alert.reset();

    await controller.logSet();
    expect(alert.calls, ['schedule']);
    expect(secondsUntil(alert.scheduled.single), inInclusiveRange(50, 60));
  });

  test('a drop in the middle of a round schedules nothing', () async {
    await controller.logSet();
    controller.startDrop();
    alert.reset();

    await controller.logSet();
    expect(alert.scheduled, isEmpty);
    expect(restIsActive(), isFalse);
  });

  test('a drop that fails to save leaves no alert pending', () async {
    await logFullRound();
    controller.startDrop();
    alert.reset();
    failNextLog = true;

    await controller.logSet();
    expect(alert.calls, ['schedule', 'cancel']);
    expect(restIsActive(), isFalse);

    // Backing out afterwards picks the interrupted rest up again.
    controller.cancelDrop();
    expect(alert.calls.last, 'schedule');
    expect(restIsActive(), isTrue);
  });
}
