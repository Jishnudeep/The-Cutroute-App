import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/cardio/cardio_models.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/today/today_logic.dart';
import 'package:cutroute/features/weight/weight_models.dart';
import 'package:cutroute/features/workouts/workout_models.dart';

void main() {
  final today = DateTime(2026, 12, 23);

  group('formatLogSheetTitle', () {
    test('uses Log for today', () {
      expect(formatLogSheetTitle(today, today), 'Log');
    });

    test('uses Log for yesterday', () {
      expect(
        formatLogSheetTitle(DateTime(2026, 12, 22), today),
        'Log for yesterday',
      );
    });

    test('names older days with weekday, day and short month', () {
      expect(
        formatLogSheetTitle(DateTime(2026, 12, 19), today),
        'Log for Sat 19 Dec',
      );
    });
  });

  group('formatLogSheetWeightSubtitle', () {
    WeightLogEntry entry(DateTime date, double kg) => WeightLogEntry(
      id: 'w-${date.day}',
      weightKg: kg,
      date: date,
      createdAt: date,
      updatedAt: date,
    );

    test('shows Log a weigh-in while loading or on error', () {
      expect(
        formatLogSheetWeightSubtitle(
          today: today,
          isLoading: true,
          hasError: false,
          history: [entry(today, 82.4)],
          latest: entry(today, 82.4),
        ),
        'Log a weigh-in',
      );
      expect(
        formatLogSheetWeightSubtitle(
          today: today,
          isLoading: false,
          hasError: true,
          history: [entry(today, 82.4)],
          latest: entry(today, 82.4),
        ),
        'Log a weigh-in',
      );
    });

    test('shows No weigh-in yet when loaded and empty', () {
      expect(
        formatLogSheetWeightSubtitle(
          today: today,
          isLoading: false,
          hasError: false,
          history: const [],
          latest: null,
        ),
        'No weigh-in yet',
      );
    });

    test('formats today, yesterday, and older dates like Next', () {
      expect(
        formatLogSheetWeightSubtitle(
          today: today,
          isLoading: false,
          hasError: false,
          history: [entry(today, 82.4)],
          latest: null,
        ),
        'Last: 82.4 kg today',
      );
      expect(
        formatLogSheetWeightSubtitle(
          today: today,
          isLoading: false,
          hasError: false,
          history: [entry(DateTime(2026, 12, 22), 82.4)],
          latest: null,
        ),
        'Last: 82.4 kg yesterday',
      );
      expect(
        formatLogSheetWeightSubtitle(
          today: today,
          isLoading: false,
          hasError: false,
          history: [entry(DateTime(2026, 12, 19), 82.4)],
          latest: null,
        ),
        'Last: 82.4 kg on 19 Dec',
      );
    });
  });

  group('formatLogSheetStepsSubtitle', () {
    final steps = [
      StepDay(
        id: 's1',
        userId: 'u1',
        date: '2026-12-23',
        stepCount: 6240,
        createdAt: DateTime(2026, 12, 23),
        updatedAt: DateTime(2026, 12, 23),
      ),
      StepDay(
        id: 's2',
        userId: 'u1',
        date: '2026-12-19',
        stepCount: 9100,
        createdAt: DateTime(2026, 12, 19),
        updatedAt: DateTime(2026, 12, 19),
      ),
    ];

    test('shows no number while loading or on error', () {
      expect(
        formatLogSheetStepsSubtitle(
          isToday: true,
          selectedDay: today,
          isLoading: true,
          hasError: false,
          steps: steps,
        ),
        'Log steps',
      );
      expect(
        formatLogSheetStepsSubtitle(
          isToday: false,
          selectedDay: DateTime(2026, 12, 19),
          isLoading: false,
          hasError: true,
          steps: steps,
        ),
        'Log steps',
      );
    });

    test('shows Not logged yet when no entry for day', () {
      expect(
        formatLogSheetStepsSubtitle(
          isToday: true,
          selectedDay: DateTime(2026, 12, 20),
          isLoading: false,
          hasError: false,
          steps: steps,
        ),
        'Not logged yet',
      );
    });

    test('formats today vs past day counts', () {
      expect(
        formatLogSheetStepsSubtitle(
          isToday: true,
          selectedDay: today,
          isLoading: false,
          hasError: false,
          steps: steps,
        ),
        '6,240 so far today',
      );
      expect(
        formatLogSheetStepsSubtitle(
          isToday: false,
          selectedDay: DateTime(2026, 12, 19),
          isLoading: false,
          hasError: false,
          steps: steps,
        ),
        '9,100 that day',
      );
    });
  });

  group('formatLogSheetWorkoutSubtitle', () {
    const routine = Routine(
      id: 'r1',
      name: 'Push Day A',
      exercises: [
        RoutineExercise(
          id: 're1',
          exerciseId: 'ex1',
          name: 'Bench Press',
          muscleGroup: MuscleGroup.chest,
          sortOrder: 0,
          targetSets: 3,
          targetRepsMin: 8,
        ),
      ],
    );

    test('formats start, resume, and build routine', () {
      expect(
        formatLogSheetWorkoutSubtitle(
          const TodayWorkoutNextData(
            kind: TodayWorkoutNextKind.start,
            title: 'Push Day A',
            buttonLabel: 'Start',
            routine: routine,
          ),
        ),
        'Next: Push Day A',
      );
      expect(
        formatLogSheetWorkoutSubtitle(
          TodayWorkoutNextData(
            kind: TodayWorkoutNextKind.resume,
            title: 'Push Day A',
            buttonLabel: 'Resume',
            routine: routine,
            activeSession: WorkoutSession(
              id: 'ws1',
              routineId: 'r1',
              startTime: DateTime(2026, 12, 23, 10),
              status: 'in_progress',
              localDate: '2026-12-23',
            ),
          ),
        ),
        'Resume Push Day A',
      );
      expect(
        formatLogSheetWorkoutSubtitle(
          const TodayWorkoutNextData(
            kind: TodayWorkoutNextKind.buildRoutine,
            title: 'Build a routine',
            buttonLabel: 'Build',
          ),
        ),
        'Build a routine',
      );
    });
  });

  group('buildLogSheetWorkoutState', () {
    const push = Routine(
      id: 'r1',
      name: 'Push Day A',
      exercises: [
        RoutineExercise(
          id: 're1',
          exerciseId: 'ex1',
          name: 'Bench Press',
          muscleGroup: MuscleGroup.chest,
          sortOrder: 0,
          targetSets: 3,
          targetRepsMin: 8,
        ),
      ],
    );
    const pull = Routine(
      id: 'r2',
      name: 'Pull Day B',
      exercises: [
        RoutineExercise(
          id: 're2',
          exerciseId: 'ex2',
          name: 'Row',
          muscleGroup: MuscleGroup.back,
          sortOrder: 0,
          targetSets: 3,
          targetRepsMin: 8,
        ),
      ],
    );

    test('completed workout today still picks the next routine', () {
      final doneToday = WorkoutSession(
        id: 'ws-done',
        routineId: 'r1',
        startTime: DateTime(2026, 12, 23, 9),
        endTime: DateTime(2026, 12, 23, 10),
        status: 'completed',
        localDate: '2026-12-23',
      );
      final state = buildLogSheetWorkoutState(
        routines: const [push, pull],
        history: [doneToday],
        activeSession: null,
        isActiveLoading: false,
        hasActiveError: false,
        hasRoutinesError: false,
        hasHistoryError: false,
      );
      expect(state.subtitle, 'Next: Pull Day B');
      expect(state.openWorkoutsTab, isFalse);
      expect(state.actionData?.routine?.id, 'r2');
    });

    test(
      'active session returns Resume even when routines and history fail',
      () {
        final active = WorkoutSession(
          id: 'ws-open',
          routineId: 'r1',
          routineName: 'Push Day A',
          startTime: DateTime(2026, 12, 23, 10),
          status: 'in_progress',
          localDate: '2026-12-23',
        );
        final state = buildLogSheetWorkoutState(
          routines: null,
          history: null,
          activeSession: active,
          isActiveLoading: false,
          hasActiveError: false,
          hasRoutinesError: true,
          hasHistoryError: true,
        );
        expect(state.subtitle, 'Resume Push Day A');
        expect(state.openWorkoutsTab, isFalse);
        expect(state.actionData?.kind, TodayWorkoutNextKind.resume);
      },
    );

    test('loading or error with nothing in progress opens Workouts', () {
      for (final state in [
        buildLogSheetWorkoutState(
          routines: const [push],
          history: const [],
          activeSession: null,
          isActiveLoading: true,
          hasActiveError: false,
          hasRoutinesError: false,
          hasHistoryError: false,
        ),
        buildLogSheetWorkoutState(
          routines: const [push],
          history: const [],
          activeSession: null,
          isActiveLoading: false,
          hasActiveError: true,
          hasRoutinesError: false,
          hasHistoryError: false,
        ),
        buildLogSheetWorkoutState(
          routines: null,
          history: const [],
          activeSession: null,
          isActiveLoading: false,
          hasActiveError: false,
          hasRoutinesError: true,
          hasHistoryError: false,
        ),
        buildLogSheetWorkoutState(
          routines: const [push],
          history: null,
          activeSession: null,
          isActiveLoading: false,
          hasActiveError: false,
          hasRoutinesError: false,
          hasHistoryError: true,
        ),
      ]) {
        expect(state.subtitle, 'Start a workout');
        expect(state.openWorkoutsTab, isTrue);
        expect(state.actionData, isNull);
      }
    });

    test('no routines returns Build a routine', () {
      final state = buildLogSheetWorkoutState(
        routines: const [],
        history: const [],
        activeSession: null,
        isActiveLoading: false,
        hasActiveError: false,
        hasRoutinesError: false,
        hasHistoryError: false,
      );
      expect(state.subtitle, 'Build a routine');
      expect(state.openWorkoutsTab, isFalse);
      expect(state.actionData?.kind, TodayWorkoutNextKind.buildRoutine);
    });
  });
}
