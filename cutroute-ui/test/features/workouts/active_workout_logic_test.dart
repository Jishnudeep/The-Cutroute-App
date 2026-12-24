import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/lifts/lift_models.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/active_workout_logic.dart';
import 'package:cutroute/features/workouts/workout_models.dart';

LiftHistoryPoint _point({
  required String id,
  required String date,
  required List<LiftSet> sets,
  double? volumeKg,
  double? est1rmKg,
}) {
  final vol =
      volumeKg ?? sets.fold<double>(0, (sum, s) => sum + s.weightKg * s.reps);
  final best =
      est1rmKg ??
      sets.fold<double>(0, (m, s) {
        final e = estimate1rm(s.weightKg, s.reps);
        return e > m ? e : m;
      });
  return LiftHistoryPoint(
    sessionId: id,
    localDateWire: date,
    localDate: DateTime.parse(date),
    topWeightKg: sets.isEmpty
        ? 0
        : sets.map((s) => s.weightKg).reduce((a, b) => a > b ? a : b),
    topReps: sets.isEmpty
        ? 0
        : sets.map((s) => s.reps).reduce((a, b) => a > b ? a : b),
    est1rmKg: best,
    volumeKg: vol,
    isPr: false,
    sets: sets,
  );
}

void main() {
  group('estimate1rm', () {
    test('matches server Epley formula and returns weight for 1 rep', () {
      expect(estimate1rm(100, 1), 100.0);
      expect(estimate1rm(80, 8), 101.33);
      expect(estimate1rm(82.5, 8), 104.5);
      expect(estimate1rm(0, 10), 0.0);
      expect(estimate1rm(80, 0), 0.0);
    });
  });

  group('formatRestTime', () {
    test('formats remaining seconds as M:SS', () {
      expect(formatRestTime(0), '0:00');
      expect(formatRestTime(5), '0:05');
      expect(formatRestTime(42), '0:42');
      expect(formatRestTime(60), '1:00');
      expect(formatRestTime(125), '2:05');
    });
  });

  group('formatSetDisplay', () {
    test('omits trailing .0 and shows reps only for 0 kg', () {
      expect(formatSetDisplay(80.0, 8), '80 × 8');
      expect(formatSetDisplay(82.5, 7), '82.5 × 7');
      expect(formatSetDisplay(0.0, 8), '8 reps');
      expect(formatSetDisplay(0.0, 1), '1 rep');
    });
  });

  group('computeTodayBestFlags', () {
    final hist = [
      _point(
        id: 'h1',
        date: '2026-12-01',
        sets: const [LiftSet(setNumber: 1, reps: 8, weightKg: 80)],
      ),
    ];

    test('marks set strictly beating history and earlier sets today', () {
      final today = const [
        // 82.5 x 8 -> 104.5 > 101.33 (Best)
        LoggedSet(
          clientId: 'c1',
          exerciseId: 'ex-1',
          setNumber: 1,
          reps: 8,
          weightKg: 82.5,
        ),
        // 82.5 x 8 -> equals set 1 (not Best)
        LoggedSet(
          clientId: 'c2',
          exerciseId: 'ex-1',
          setNumber: 2,
          reps: 8,
          weightKg: 82.5,
        ),
        // 85 x 8 -> 107.67 > 104.5 (Best)
        LoggedSet(
          clientId: 'c3',
          exerciseId: 'ex-1',
          setNumber: 3,
          reps: 8,
          weightKg: 85.0,
        ),
      ];
      expect(computeTodayBestFlags(todaySets: today, history: hist), [
        true,
        false,
        true,
      ]);
    });

    test(
      'never marks equal to history, first time, 0 kg, or unloaded history',
      () {
        const equal = [
          LoggedSet(
            clientId: 'c1',
            exerciseId: 'ex-1',
            setNumber: 1,
            reps: 8,
            weightKg: 80.0,
          ),
        ];
        expect(computeTodayBestFlags(todaySets: equal, history: hist), [false]);
        expect(computeTodayBestFlags(todaySets: equal, history: const []), [
          false,
        ]);
        expect(computeTodayBestFlags(todaySets: equal, history: null), [false]);

        const bw = [
          LoggedSet(
            clientId: 'c1',
            exerciseId: 'ex-1',
            setNumber: 1,
            reps: 20,
            weightKg: 0.0,
          ),
        ];
        expect(computeTodayBestFlags(todaySets: bw, history: hist), [false]);
      },
    );

    test('ignores currentSessionId when present in history', () {
      const today = [
        LoggedSet(
          clientId: 'c1',
          exerciseId: 'ex-1',
          setNumber: 1,
          reps: 8,
          weightKg: 82.5,
        ),
      ];
      final withCurrent = [
        ...hist,
        _point(
          id: 'cur',
          date: '2026-12-15',
          sets: const [LiftSet(setNumber: 1, reps: 8, weightKg: 82.5)],
        ),
      ];
      expect(
        computeTodayBestFlags(
          todaySets: today,
          history: withCurrent,
          currentSessionId: 'cur',
        ),
        [true],
      );
    });
  });

  group('buildSetTableRows', () {
    const ex = RoutineExercise(
      id: 're-1',
      exerciseId: 'ex-1',
      name: 'Bench press',
      muscleGroup: MuscleGroup.chest,
      sortOrder: 1,
      targetSets: 4,
      targetRepsMin: 8,
      startWeightKg: 80,
    );

    test(
      'handles fewer previous sets, Now row, and no extra Now row at end',
      () {
        final prog = ExerciseProgress(
          exercise: ex,
          previous: const PreviousSets(
            localDate: '2026-12-10',
            sets: [
              PreviousSetItem(setNumber: 1, reps: 8, weightKg: 80),
              PreviousSetItem(setNumber: 2, reps: 7, weightKg: 80),
            ],
          ),
          logged: const [
            LoggedSet(
              clientId: 'c1',
              exerciseId: 'ex-1',
              setNumber: 1,
              reps: 8,
              weightKg: 82.5,
            ),
          ],
        );

        final rows = buildSetTableRows(
          progress: prog,
          currentSet: 2,
          history: const [],
        );
        expect(rows, hasLength(4));
        expect(rows[0].lastTimeLabel, '80 × 8');
        expect(rows[0].todayLabel, '82.5 × 8');
        expect(rows[0].isDone, isTrue);
        expect(rows[1].lastTimeLabel, '80 × 7');
        expect(rows[1].todayLabel, 'Now');
        expect(rows[1].isCurrent, isTrue);
        expect(rows[2].lastTimeLabel, 'None');
        expect(rows[2].todayLabel, '');
        expect(rows[3].lastTimeLabel, 'None');

        final allDone = prog.copyWith(
          logged: const [
            LoggedSet(
              clientId: '1',
              exerciseId: 'ex-1',
              setNumber: 1,
              reps: 8,
              weightKg: 80,
            ),
            LoggedSet(
              clientId: '2',
              exerciseId: 'ex-1',
              setNumber: 2,
              reps: 8,
              weightKg: 80,
            ),
            LoggedSet(
              clientId: '3',
              exerciseId: 'ex-1',
              setNumber: 3,
              reps: 8,
              weightKg: 80,
            ),
            LoggedSet(
              clientId: '4',
              exerciseId: 'ex-1',
              setNumber: 4,
              reps: 8,
              weightKg: 80,
            ),
          ],
        );
        final doneRows = buildSetTableRows(
          progress: allDone,
          currentSet: 5,
          history: const [],
        );
        expect(doneRows, hasLength(4));
        expect(doneRows.any((r) => r.isCurrent), isFalse);
      },
    );
  });

  group('buildVolumeSummary and shouldShowVolumeBlock', () {
    final today = DateTime(2026, 12, 15);

    test('caps completed bars at 8 plus today and computes totals', () {
      final hist = [
        for (var i = 1; i <= 10; i++)
          _point(
            id: 's$i',
            date: '2026-11-${i.toString().padLeft(2, '0')}',
            sets: [LiftSet(setNumber: 1, reps: 10, weightKg: 100)],
            volumeKg: i * 100.0,
          ),
      ];
      final summary = buildVolumeSummary(
        exerciseName: 'Bench press',
        todaySets: const [
          LoggedSet(
            clientId: 't1',
            exerciseId: 'ex-1',
            setNumber: 1,
            reps: 8,
            weightKg: 82.5,
          ),
          LoggedSet(
            clientId: 't2',
            exerciseId: 'ex-1',
            setNumber: 2,
            reps: 7,
            weightKg: 82.5,
          ),
        ],
        history: hist,
        today: today,
      );
      expect(summary, isNotNull);
      expect(summary!.isBodyweight, isFalse);
      expect(summary.bars, hasLength(9)); // last 8 + today
      expect(summary.bars.first.value, 300.0); // s3
      expect(summary.bars.last.value, 1237.5);
      expect(summary.todayValue, 1237.5);
      expect(summary.lastTimeValue, 1000.0);
      expect(summary.firstDateLabel, '3 Nov');
      expect(
        shouldShowVolumeBlock(
          screenHeight: 844,
          textScale: 1.0,
          summary: summary,
        ),
        isTrue,
      );
      expect(
        shouldShowVolumeBlock(
          screenHeight: 699,
          textScale: 1.0,
          summary: summary,
        ),
        isFalse,
      );
      expect(
        shouldShowVolumeBlock(
          screenHeight: 844,
          textScale: 1.2,
          summary: summary,
        ),
        isFalse,
      );
    });

    test(
      'uses reps for bodyweight exercises and returns null on first time',
      () {
        expect(
          buildVolumeSummary(
            exerciseName: 'Pull ups',
            todaySets: const [],
            history: const [],
            today: today,
          ),
          isNull,
        );
        final bwHist = [
          _point(
            id: 'b1',
            date: '2026-12-10',
            sets: const [
              LiftSet(setNumber: 1, reps: 10, weightKg: 0),
              LiftSet(setNumber: 2, reps: 8, weightKg: 0),
            ],
            volumeKg: 0,
          ),
        ];
        final summary = buildVolumeSummary(
          exerciseName: 'Pull ups',
          todaySets: const [
            LoggedSet(
              clientId: 't1',
              exerciseId: 'ex-bw',
              setNumber: 1,
              reps: 12,
              weightKg: 0,
            ),
          ],
          history: bwHist,
          today: today,
        );
        expect(summary!.isBodyweight, isTrue);
        expect(summary.todayValue, 12);
        expect(summary.lastTimeValue, 18);
        expect(summary.semanticLabel, contains('reps'));
        expect(summary.semanticLabel, isNot(contains('kg')));
      },
    );
  });
}
