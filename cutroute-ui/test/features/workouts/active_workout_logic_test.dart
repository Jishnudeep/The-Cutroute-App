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

  group('dropset counting in active workout logic', () {
    const ex = RoutineExercise(
      id: 're-1',
      exerciseId: 'ex-1',
      name: 'Bench press',
      muscleGroup: MuscleGroup.chest,
      sortOrder: 1,
      targetSets: 3,
      targetRepsMin: 8,
      startWeightKg: 80,
    );

    test('buildSetTableRows uses main sets only for rows and Best flags', () {
      final hist = [
        _point(
          id: 'h1',
          date: '2026-12-01',
          sets: const [LiftSet(setNumber: 1, reps: 8, weightKg: 80)],
        ),
      ];
      final prog = ExerciseProgress(
        exercise: ex,
        previous: const PreviousSets(
          localDate: '2026-12-10',
          sets: [
            PreviousSetItem(setNumber: 1, dropIndex: 0, reps: 8, weightKg: 80),
            PreviousSetItem(setNumber: 1, dropIndex: 1, reps: 6, weightKg: 60),
          ],
        ),
        logged: const [
          LoggedSet(
            clientId: 'm1',
            exerciseId: 'ex-1',
            setNumber: 1,
            dropIndex: 0,
            reps: 8,
            weightKg: 82.5,
          ),
          // Drop with heavier dummy weight should never trigger Best or extra row.
          LoggedSet(
            clientId: 'd1',
            exerciseId: 'ex-1',
            setNumber: 1,
            dropIndex: 1,
            reps: 6,
            weightKg: 120,
          ),
        ],
      );

      final rows = buildSetTableRows(
        progress: prog,
        currentSet: 2,
        history: hist,
      );
      expect(rows, hasLength(3));
      // Both cells show a set's drops after its main set.
      expect(rows[0].lastTimeLabel, '80 × 8 → 60 × 6');
      expect(rows[0].todayLabel, '82.5 × 8 → 120 × 6');
      expect(rows[0].isBest, isTrue);
      expect(rows[1].isCurrent, isTrue);
      expect(rows[1].isDone, isFalse);
    });

    test(
      'buildSetTableRows puts Best mark on the right main set when drops sit between main sets',
      () {
        final hist = [
          _point(
            id: 'h1',
            date: '2026-12-01',
            sets: const [LiftSet(setNumber: 1, reps: 8, weightKg: 80)],
          ),
        ];
        final prog = ExerciseProgress(
          exercise: ex,
          logged: const [
            // Main 1: 82.5 x 8 (1RM 104.5 > 101.33 -> Best)
            LoggedSet(
              clientId: 'm1',
              exerciseId: 'ex-1',
              setNumber: 1,
              dropIndex: 0,
              reps: 8,
              weightKg: 82.5,
            ),
            // Drop between main 1 and main 2: 60 x 6 (not Best)
            LoggedSet(
              clientId: 'd1',
              exerciseId: 'ex-1',
              setNumber: 1,
              dropIndex: 1,
              reps: 6,
              weightKg: 60,
            ),
            // Main 2: 85 x 8 (1RM 107.67 > 104.5 -> Best)
            LoggedSet(
              clientId: 'm2',
              exerciseId: 'ex-1',
              setNumber: 2,
              dropIndex: 0,
              reps: 8,
              weightKg: 85,
            ),
          ],
        );

        final rows = buildSetTableRows(
          progress: prog,
          currentSet: 3,
          history: hist,
        );
        expect(rows, hasLength(3));
        expect(rows[0].isBest, isTrue);
        expect(rows[1].isBest, isTrue);
        expect(rows[2].isBest, isFalse);
      },
    );

    test('buildVolumeSummary includes drops in volume and total reps', () {
      final hist = [
        _point(
          id: 'h1',
          date: '2026-12-01',
          sets: const [LiftSet(setNumber: 1, reps: 8, weightKg: 80)],
          volumeKg: 640,
        ),
      ];
      final summary = buildVolumeSummary(
        exerciseName: 'Bench press',
        todaySets: const [
          LoggedSet(
            clientId: 'm1',
            exerciseId: 'ex-1',
            setNumber: 1,
            dropIndex: 0,
            reps: 8,
            weightKg: 100,
          ),
          LoggedSet(
            clientId: 'd1',
            exerciseId: 'ex-1',
            setNumber: 1,
            dropIndex: 1,
            reps: 6,
            weightKg: 80,
          ),
        ],
        history: hist,
        today: DateTime(2026, 12, 28),
      );
      expect(summary!.todayValue, 1280.0);
    });
  });

  group('superset progression (nextExerciseAfterSet, landing, resume)', () {
    List<SupersetStepExercise> makeList(
      List<int?> groups,
      List<int> targets,
      List<int> counts,
    ) => [
      for (var i = 0; i < groups.length; i++)
        SupersetStepExercise(
          supersetGroup: groups[i],
          targetSets: targets[i],
          mainSetsDone: counts[i],
        ),
    ];

    test('3+3 superset followed by another exercise', () {
      final counts = [0, 0, 0];
      final groups = [1, 1, null];
      final targets = [3, 3, 2];
      final steps = <(int, bool)>[];
      var idx = 0;
      for (var i = 0; i < 6; i++) {
        counts[idx]++;
        final r = nextExerciseAfterSet(
          exercises: makeList(groups, targets, counts),
          loggedIndex: idx,
        );
        steps.add((r.index, r.shouldRest));
        idx = r.index;
      }
      expect(steps, [
        (1, false),
        (0, true),
        (1, false),
        (0, true),
        (1, false),
        (2, true),
      ]);
    });

    test(
      'three members with targets 3, 2, 3 follow A B C rest A B C rest A C rest next',
      () {
        final counts = [0, 0, 0, 0];
        final groups = [1, 1, 1, null];
        final targets = [3, 2, 3, 2];
        final steps = <(int, bool)>[];
        var idx = 0;
        for (var i = 0; i < 8; i++) {
          counts[idx]++;
          final r = nextExerciseAfterSet(
            exercises: makeList(groups, targets, counts),
            loggedIndex: idx,
          );
          steps.add((r.index, r.shouldRest));
          idx = r.index;
        }
        expect(steps, [
          (1, false), // after A1 -> B
          (2, false), // after B1 -> C
          (0, true), // after C1 -> rest, A
          (1, false), // after A2 -> B
          (2, false), // after B2 -> C
          (0, true), // after C2 -> rest, A
          (2, false), // after A3 -> C (B done)
          (3, true), // after C3 -> rest, next
        ]);
      },
    );

    test(
      'one member done twice first: A, tap A, A again -> B no rest, B rest, B rest, A',
      () {
        final groups = [1, 1];
        final targets = [3, 3];

        // Log A (1, 0) -> B, no rest
        expect(
          nextExerciseAfterSet(
            exercises: makeList(groups, targets, [1, 0]),
            loggedIndex: 0,
          ),
          const NextExerciseResult(index: 1, shouldRest: false),
        );
        // Tap A, log A again (2, 0) -> B, no rest
        expect(
          nextExerciseAfterSet(
            exercises: makeList(groups, targets, [2, 0]),
            loggedIndex: 0,
          ),
          const NextExerciseResult(index: 1, shouldRest: false),
        );
        // Log B (2, 1) -> B, rest
        expect(
          nextExerciseAfterSet(
            exercises: makeList(groups, targets, [2, 1]),
            loggedIndex: 1,
          ),
          const NextExerciseResult(index: 1, shouldRest: true),
        );
        // Log B (2, 2) -> A, rest
        expect(
          nextExerciseAfterSet(
            exercises: makeList(groups, targets, [2, 2]),
            loggedIndex: 1,
          ),
          const NextExerciseResult(index: 0, shouldRest: true),
        );
      },
    );

    test('extra set on a finished member moves on properly', () {
      // All finished -> go to next exercise with rest
      expect(
        nextExerciseAfterSet(
          exercises: makeList([1, 1, null], [2, 2, 2], [3, 2, 0]),
          loggedIndex: 0,
        ),
        const NextExerciseResult(index: 2, shouldRest: true),
      );
      // Partner still open -> go to partner with no rest
      expect(
        nextExerciseAfterSet(
          exercises: makeList([1, 1, null], [2, 2, 2], [3, 1, 0]),
          loggedIndex: 0,
        ),
        const NextExerciseResult(index: 1, shouldRest: false),
      );
    });

    test(
      'superset as the last thing in the routine stays on logged index with rest',
      () {
        expect(
          nextExerciseAfterSet(
            exercises: makeList([1, 1], [2, 2], [2, 2]),
            loggedIndex: 1,
          ),
          const NextExerciseResult(index: 1, shouldRest: true),
        );
        expect(
          nextExerciseAfterSet(
            exercises: makeList([1, 1], [2, 2], [2, 2]),
            loggedIndex: 0,
          ),
          const NextExerciseResult(index: 0, shouldRest: true),
        );
      },
    );

    test(
      'two supersets directly after each other land on open member with fewest sets',
      () {
        // Finishing superset 1 (indices 0,1) lands on superset 2 (indices 2,3).
        // Since index 2 already has 1 set and index 3 has 0, land on 3.
        expect(
          nextExerciseAfterSet(
            exercises: makeList([1, 1, 2, 2], [2, 2, 2, 2], [2, 2, 1, 0]),
            loggedIndex: 1,
          ),
          const NextExerciseResult(index: 3, shouldRest: true),
        );
        // Non-superset before a superset also applies landing.
        expect(
          nextExerciseAfterSet(
            exercises: makeList([null, 1, 1], [2, 2, 2], [2, 1, 0]),
            loggedIndex: 0,
          ),
          const NextExerciseResult(index: 2, shouldRest: true),
        );
      },
    );

    test('routine without supersets behaves exactly as before', () {
      expect(
        nextExerciseAfterSet(
          exercises: makeList([null, null], [3, 3], [1, 0]),
          loggedIndex: 0,
        ),
        const NextExerciseResult(index: 0, shouldRest: true),
      );
      expect(
        nextExerciseAfterSet(
          exercises: makeList([null, null], [3, 3], [3, 0]),
          loggedIndex: 0,
        ),
        const NextExerciseResult(index: 1, shouldRest: true),
      );
      expect(
        nextExerciseAfterSet(
          exercises: makeList([null, null], [3, 3], [3, 3]),
          loggedIndex: 1,
        ),
        const NextExerciseResult(index: 1, shouldRest: true),
      );
    });

    test('lone group number is not treated as a superset', () {
      expect(
        nextExerciseAfterSet(
          exercises: makeList([1, null, 1], [2, 2, 2], [1, 0, 0]),
          loggedIndex: 0,
        ),
        const NextExerciseResult(index: 0, shouldRest: true),
      );
    });

    test(
      'resumeExerciseIndex picks first open exercise then applies landing',
      () {
        // Mid-round in superset
        expect(
          resumeExerciseIndex(
            makeList([1, 1, 1, null], [3, 2, 3, 2], [1, 0, 0, 0]),
          ),
          1,
        );
        // Between rounds
        expect(
          resumeExerciseIndex(
            makeList([1, 1, 1, null], [3, 2, 3, 2], [1, 1, 1, 0]),
          ),
          0,
        );
        // All done
        expect(resumeExerciseIndex(makeList([1, 1], [2, 2], [2, 2])), 0);
        // First exercise done, second is superset with B behind A
        expect(
          resumeExerciseIndex(makeList([null, 1, 1], [2, 3, 3], [2, 1, 0])),
          2,
        );
      },
    );
  });
}
