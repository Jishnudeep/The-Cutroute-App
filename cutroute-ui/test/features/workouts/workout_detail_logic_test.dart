import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/features/workouts/workout_detail_logic.dart';
import 'package:cutroute/features/workouts/workout_models.dart';

WorkoutDetail _detail({
  String? routineName = 'Push Day A',
  int? durationMinutes = 62,
  int? effort = 8,
  String? effortLabel = 'Very Hard',
  String? privateNote = 'Tight shoulder',
  List<String> recordExerciseIds = const [],
  List<WorkoutDetailSet> sets = const [],
}) {
  return WorkoutDetail(
    id: 'w-1',
    routineName: routineName,
    startTime: DateTime.utc(2026, 12, 15, 17, 40),
    endTime: DateTime.utc(2026, 12, 15, 18, 42),
    status: 'completed',
    localDate: '2026-12-15',
    durationMinutes: durationMinutes,
    effort: effort,
    effortLabel: effortLabel,
    privateNote: privateNote,
    recordExerciseIds: recordExerciseIds,
    sets: sets,
  );
}

void main() {
  group('summarizeWorkoutDetail', () {
    test(
      'groups exercises in logged order and computes totals and records',
      () {
        final detail = _detail(
          recordExerciseIds: const ['ex-bench'],
          sets: const [
            WorkoutDetailSet(
              id: '1',
              exerciseId: 'ex-bench',
              exerciseName: 'Bench press',
              setNumber: 1,
              reps: 8,
              weightKg: 80,
            ),
            WorkoutDetailSet(
              id: '2',
              exerciseId: 'ex-bench',
              exerciseName: 'Bench press',
              setNumber: 2,
              reps: 7,
              weightKg: 80,
            ),
            WorkoutDetailSet(
              id: '3',
              exerciseId: 'ex-pull',
              exerciseName: 'Pull up',
              setNumber: 1,
              reps: 10,
              weightKg: 0,
            ),
            WorkoutDetailSet(
              id: '4',
              exerciseId: 'ex-pull',
              exerciseName: 'Pull up',
              setNumber: 2,
              reps: 8,
              weightKg: 0,
            ),
          ],
        );

        final summary = summarizeWorkoutDetail(detail);
        expect(summary.hasSets, isTrue);
        expect(summary.isAllBodyweight, isFalse);
        expect(summary.totalVolumeKg, 1200);
        expect(summary.totalReps, 33);
        expect(summary.setCount, 4);
        expect(summary.hasFeedback, isTrue);
        expect(summary.effortCaption, 'effort, very hard');
        expect(summary.exercises.map((e) => e.exerciseId), [
          'ex-bench',
          'ex-pull',
        ]);

        expect(summary.exercises[0].isRecord, isTrue);
        expect(summary.exercises[0].isBodyweight, isFalse);
        expect(summary.exercises[0].totalVolumeKg, 1200);
        expect(summary.exercises[0].setsLabel, '80 kg × 8, 7');

        expect(summary.exercises[1].isRecord, isFalse);
        expect(summary.exercises[1].isBodyweight, isTrue);
        expect(summary.exercises[1].totalReps, 18);
        expect(summary.exercises[1].setsLabel, '10, 8 reps');
      },
    );

    test('all-bodyweight workout sets isAllBodyweight and totals reps', () {
      final detail = _detail(
        sets: const [
          WorkoutDetailSet(
            id: '1',
            exerciseId: 'ex-pull',
            exerciseName: 'Pull up',
            setNumber: 1,
            reps: 12,
            weightKg: 0,
          ),
          WorkoutDetailSet(
            id: '2',
            exerciseId: 'ex-pull',
            exerciseName: 'Pull up',
            setNumber: 2,
            reps: 10,
            weightKg: 0,
          ),
        ],
      );
      final summary = summarizeWorkoutDetail(detail);
      expect(summary.isAllBodyweight, isTrue);
      expect(summary.totalReps, 22);
      expect(summary.totalVolumeKg, 0);
    });

    test('empty sets sets hasSets to false', () {
      final summary = summarizeWorkoutDetail(_detail(sets: const []));
      expect(summary.hasSets, isFalse);
    });

    test('missing feedback omits effort column', () {
      final summary = summarizeWorkoutDetail(
        _detail(effort: null, effortLabel: null, privateNote: null),
      );
      expect(summary.hasFeedback, isFalse);
      expect(summary.effortCaption, isNull);
    });
  });

  group('formatWorkoutDateLine', () {
    final today = DateTime(2026, 12, 16);

    test('shows local start and end times without year when same year', () {
      final start = DateTime(2026, 12, 15, 17, 40);
      final end = DateTime(2026, 12, 15, 18, 42);
      expect(
        formatWorkoutDateLine(start, end, today),
        'Tuesday 15 December, 17:40 to 18:42',
      );
    });

    test('shows only start time when end is null', () {
      final start = DateTime(2026, 12, 15, 8, 5);
      expect(
        formatWorkoutDateLine(start, null, today),
        'Tuesday 15 December, 08:05',
      );
    });

    test('adds year when not this year', () {
      final start = DateTime(2025, 12, 15, 17, 40);
      final end = DateTime(2025, 12, 15, 18, 42);
      expect(
        formatWorkoutDateLine(start, end, today),
        'Monday 15 December 2025, 17:40 to 18:42',
      );
    });
  });

  group('completedSessionsForDay', () {
    test('keeps only completed sessions for that day, sorted oldest first', () {
      final history = [
        WorkoutSession(
          id: 'pm',
          routineName: 'Evening',
          startTime: DateTime.utc(2026, 12, 15, 18, 0),
          status: 'completed',
          localDate: '2026-12-15',
        ),
        WorkoutSession(
          id: 'cancel',
          routineName: 'Discarded',
          startTime: DateTime.utc(2026, 12, 15, 12, 0),
          status: 'cancelled',
          localDate: '2026-12-15',
        ),
        WorkoutSession(
          id: 'other-day',
          routineName: 'Yesterday',
          startTime: DateTime.utc(2026, 12, 14, 10, 0),
          status: 'completed',
          localDate: '2026-12-14',
        ),
        WorkoutSession(
          id: 'am',
          routineName: 'Morning',
          startTime: DateTime.utc(2026, 12, 15, 8, 0),
          status: 'completed',
          localDate: '2026-12-15',
        ),
        WorkoutSession(
          id: 'prog',
          routineName: 'Open',
          startTime: DateTime.utc(2026, 12, 15, 20, 0),
          status: 'in_progress',
          localDate: '2026-12-15',
        ),
      ];

      final res = completedSessionsForDay(history, DateTime(2026, 12, 15));
      expect(res.map((s) => s.id), ['am', 'pm']);
    });
  });
}
