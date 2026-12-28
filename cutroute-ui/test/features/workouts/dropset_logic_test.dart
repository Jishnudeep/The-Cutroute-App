import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/lifts/lift_models.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/active_workout_logic.dart';
import 'package:cutroute/features/workouts/dropset_logic.dart';
import 'package:cutroute/features/workouts/workout_models.dart';

void main() {
  group('Set models JSON and defaults', () {
    test('LoggedSet defaults missing keys and serializes properly', () {
      final oldJson = <String, dynamic>{
        'id': 's1',
        'client_id': 'c1',
        'exercise_id': 'ex-1',
        'set_number': 1,
        'reps': 8,
        'weight_kg': 100.0,
      };
      final oldSet = LoggedSet.fromJson(oldJson);
      expect(oldSet.dropIndex, 0);
      expect(oldSet.supersetGroup, isNull);
      expect(oldSet.loggedAt, isNull);

      final outOld = oldSet.toJson();
      expect(outOld['drop_index'], 0);
      expect(outOld.containsKey('superset_group'), isFalse);
      expect(outOld.containsKey('logged_at'), isFalse);

      final fullSet = LoggedSet.fromJson({
        ...oldJson,
        'drop_index': 2,
        'superset_group': 1,
        'logged_at': '2026-12-28T10:15:30Z',
      });
      expect(fullSet.dropIndex, 2);
      expect(fullSet.supersetGroup, 1);
      expect(fullSet.loggedAt, DateTime.utc(2026, 12, 28, 10, 15, 30));

      final outFull = fullSet.toJson();
      expect(outFull['drop_index'], 2);
      expect(outFull['superset_group'], 1);
      expect(outFull.containsKey('logged_at'), isFalse);
    });

    test(
      'WorkoutDetailSet, PreviousSetItem, and LiftSet default dropIndex',
      () {
        final detailOld = WorkoutDetailSet.fromJson({
          'id': 'd1',
          'exercise_id': 'ex-1',
          'exercise_name': 'Bench',
          'set_number': 1,
          'reps': 8,
          'weight_kg': 80,
        });
        expect(detailOld.dropIndex, 0);
        expect(detailOld.supersetGroup, isNull);

        final detailNew = WorkoutDetailSet.fromJson({
          'id': 'd2',
          'exercise_id': 'ex-1',
          'exercise_name': 'Bench',
          'set_number': 1,
          'drop_index': 1,
          'superset_group': 2,
          'reps': 6,
          'weight_kg': 60,
        });
        expect(detailNew.dropIndex, 1);
        expect(detailNew.supersetGroup, 2);

        final prevOld = PreviousSetItem.fromJson({
          'set_number': 1,
          'reps': 8,
          'weight_kg': 80,
        });
        expect(prevOld.dropIndex, 0);
        expect(prevOld.toJson()['drop_index'], 0);

        final prevDrop = PreviousSetItem.fromJson({
          'set_number': 1,
          'drop_index': 1,
          'reps': 6,
          'weight_kg': 60,
        });
        expect(prevDrop.dropIndex, 1);
        expect(prevDrop.toJson()['drop_index'], 1);

        final liftOld = LiftSet.fromJson({
          'set_number': 1,
          'reps': 8,
          'weight_kg': 80,
        });
        expect(liftOld.dropIndex, 0);

        final liftDrop = LiftSet.fromJson({
          'set_number': 1,
          'drop_index': 2,
          'reps': 5,
          'weight_kg': 50,
        });
        expect(liftDrop.dropIndex, 2);

        // All four implement SetEntry.
        final entries = <SetEntry>[
          detailOld,
          prevOld,
          liftOld,
          LoggedSet(
            clientId: 'c',
            exerciseId: 'ex-1',
            setNumber: 1,
            reps: 8,
            weightKg: 80,
          ),
        ];
        expect(entries.length, 4);
        expect(countMainSets(entries), 4);
      },
    );
  });

  group('dropset_logic', () {
    LoggedSet makeSet(
      String id, {
      String ex = 'ex-1',
      required int setNumber,
      int dropIndex = 0,
      double weightKg = 100,
      int reps = 8,
      DateTime? loggedAt,
    }) => LoggedSet(
      id: id,
      clientId: id,
      exerciseId: ex,
      setNumber: setNumber,
      dropIndex: dropIndex,
      weightKg: weightKg,
      reps: reps,
      loggedAt: loggedAt,
    );

    test('mainSetsOnly and countMainSets ignore drops', () {
      final sets = [
        makeSet('m1', setNumber: 1, dropIndex: 0),
        makeSet('d1', setNumber: 1, dropIndex: 1, weightKg: 80),
        makeSet('d2', setNumber: 1, dropIndex: 2, weightKg: 60),
        makeSet('m2', setNumber: 2, dropIndex: 0),
      ];
      expect(mainSetsOnly(sets).map((s) => s.id), ['m1', 'm2']);
      expect(countMainSets(sets), 2);
    });

    test('groupDropsets pairs drops using timestamps when present', () {
      final t0 = DateTime.utc(2026, 12, 28, 10, 0, 0);
      final main1 = makeSet('m1', setNumber: 1, loggedAt: t0);
      final main2 = makeSet(
        'm2',
        setNumber: 1,
        weightKg: 90,
        loggedAt: t0.add(const Duration(minutes: 10)),
      );
      // Drop logged after main2 even though it appears before main2 in list.
      final dropFor2 = makeSet(
        'd2',
        setNumber: 1,
        dropIndex: 1,
        weightKg: 70,
        loggedAt: t0.add(const Duration(minutes: 11)),
      );
      final dropFor1 = makeSet(
        'd1',
        setNumber: 1,
        dropIndex: 1,
        weightKg: 80,
        loggedAt: t0.add(const Duration(minutes: 1)),
      );
      final groups = groupDropsets(
        [main1, dropFor2, main2, dropFor1],
        exerciseIdOf: (s) => s.exerciseId,
        loggedAtOf: (s) => s.loggedAt,
      );
      expect(groups, hasLength(2));
      expect(groups[0].main?.id, 'm1');
      expect(groups[0].drops.map((d) => d.id), ['d1']);
      expect(groups[1].main?.id, 'm2');
      expect(groups[1].drops.map((d) => d.id), ['d2']);
    });

    test('groupDropsets falls back to list order without timestamps', () {
      final main1 = makeSet('m1', setNumber: 1);
      final drop1 = makeSet('d1', setNumber: 1, dropIndex: 1, weightKg: 80);
      final main2 = makeSet('m2', setNumber: 1, weightKg: 90);
      final drop2 = makeSet('d2', setNumber: 1, dropIndex: 1, weightKg: 70);
      final groups = groupDropsets([
        main1,
        drop1,
        main2,
        drop2,
      ], exerciseIdOf: (s) => s.exerciseId);
      expect(groups, hasLength(2));
      expect(groups[0].main?.id, 'm1');
      expect(groups[0].drops.map((d) => d.id), ['d1']);
      expect(groups[1].main?.id, 'm2');
      expect(groups[1].drops.map((d) => d.id), ['d2']);
    });

    test(
      'groupDropsets keeps different exercises separate and sorts drops',
      () {
        final a1 = makeSet('a1', ex: 'ex-a', setNumber: 1);
        final b1 = makeSet('b1', ex: 'ex-b', setNumber: 1);
        final aDrop2 = makeSet('ad2', ex: 'ex-a', setNumber: 1, dropIndex: 2);
        final aDrop1 = makeSet('ad1', ex: 'ex-a', setNumber: 1, dropIndex: 1);
        final groups = groupDropsets([
          a1,
          b1,
          aDrop2,
          aDrop1,
        ], exerciseIdOf: (s) => s.exerciseId);
        expect(groups, hasLength(2));
        expect(groups[0].main?.id, 'a1');
        expect(groups[0].drops.map((d) => d.id), ['ad1', 'ad2']);
        expect(groups[1].main?.id, 'b1');
        expect(groups[1].drops, isEmpty);
      },
    );

    test('orphan drop whose main set is missing is kept as its own entry', () {
      final m1 = makeSet('m1', setNumber: 1);
      final orphan = makeSet(
        'orphan',
        setNumber: 2,
        dropIndex: 1,
        weightKg: 60,
      );
      final m3 = makeSet('m3', setNumber: 3);
      final groups = groupDropsets([
        m1,
        orphan,
        m3,
      ], exerciseIdOf: (s) => s.exerciseId);
      expect(groups, hasLength(3));
      expect(groups[0].main?.id, 'm1');
      expect(groups[1].main, isNull);
      expect(groups[1].drops.map((d) => d.id), ['orphan']);
      expect(groups[1].setNumber, 2);
      expect(groups[2].main?.id, 'm3');
    });

    test(
      'suggestDropWeight computes 0.8 rounded to 2.5 and strictly lower',
      () {
        expect(suggestDropWeight(100), 80.0);
        expect(suggestDropWeight(80), 65.0);
        expect(suggestDropWeight(65), 52.5);
        expect(suggestDropWeight(10), 7.5);
        expect(suggestDropWeight(5), 2.5);
        expect(suggestDropWeight(2.5), 0.0);
        expect(suggestDropWeight(2.0), 0.0);
        expect(suggestDropWeight(1.0), 0.0);
        expect(suggestDropWeight(3.0), 2.5);
        expect(suggestDropWeight(0), 0.0);
        expect(suggestDropWeight(-10), 0.0);
      },
    );

    test('formatDropsetParts/Display/Spoken handle normal and bodyweight', () {
      final sets = [
        makeSet('m1', setNumber: 1, weightKg: 100, reps: 8),
        makeSet('d1', setNumber: 1, dropIndex: 1, weightKg: 80, reps: 6),
        makeSet('d2', setNumber: 1, dropIndex: 2, weightKg: 60, reps: 6),
      ];
      expect(formatDropsetParts(sets), ['100 × 8', '80 × 6', '60 × 6']);
      expect(formatDropsetDisplay(sets), '100 × 8 → 80 × 6 → 60 × 6');
      expect(
        formatDropsetSpoken(sets),
        '100 kilograms times 8, drop to 80 kilograms times 6, '
        'drop to 60 kilograms times 6',
      );

      final bwSets = [
        makeSet('m1', setNumber: 1, weightKg: 0, reps: 10),
        makeSet('d1', setNumber: 1, dropIndex: 1, weightKg: 0, reps: 1),
      ];
      expect(formatDropsetDisplay(bwSets), '10 reps → 1 rep');
      expect(formatDropsetSpoken(bwSets), '10 reps, drop to 1 rep');

      expect(formatDropsetDisplay([sets.first]), '100 × 8');
      expect(formatDropsetSpoken([sets.first]), '100 kilograms times 8');
      expect(formatDropsetSpoken(const []), '');
    });

    test(
      'buildSetTableRows formats drops, ignores drops for Best, and marks drop target',
      () {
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
        final progress = ExerciseProgress(
          exercise: ex,
          previous: const PreviousSets(
            localDate: '2026-12-20',
            sets: [
              PreviousSetItem(
                setNumber: 1,
                dropIndex: 0,
                weightKg: 80,
                reps: 8,
              ),
              PreviousSetItem(
                setNumber: 1,
                dropIndex: 1,
                weightKg: 65,
                reps: 6,
              ),
              // Old row without explicit dropIndex defaults to 0.
              PreviousSetItem(setNumber: 2, weightKg: 80, reps: 7),
            ],
          ),
          logged: [
            makeSet('m1', setNumber: 1, weightKg: 80, reps: 8),
            // Drop heavier in est 1RM (100 * 10 = 133.33 > 80 * 8 = 101.33) must NOT get Best.
            makeSet('d1', setNumber: 1, dropIndex: 1, weightKg: 100, reps: 10),
            makeSet('d2', setNumber: 1, dropIndex: 2, weightKg: 60, reps: 6),
          ],
        );
        final history = [
          LiftHistoryPoint(
            sessionId: 'old-1',
            localDateWire: '2026-12-20',
            localDate: DateTime(2026, 12, 20),
            topWeightKg: 85,
            topReps: 8,
            est1rmKg: 107.67,
            volumeKg: 680,
            isPr: false,
            sets: const [LiftSet(setNumber: 1, reps: 8, weightKg: 85)],
          ),
        ];

        final rows = buildSetTableRows(
          progress: progress,
          currentSet: 2,
          history: history,
          currentSessionId: 'curr-1',
        );
        expect(rows, hasLength(3));
        expect(rows[0].lastTimeLabel, '80 × 8 → 65 × 6');
        expect(
          rows[0].lastTimeSpoken,
          '80 kilograms times 8, drop to 65 kilograms times 6',
        );
        expect(rows[0].todayLabel, '80 × 8 → 100 × 10 → 60 × 6');
        expect(rows[0].todayParts, ['80 × 8', '100 × 10', '60 × 6']);
        expect(rows[0].isBest, isFalse);
        expect(rows[0].dropSets.map((d) => d.id), ['d1', 'd2']);
        expect(
          rows[0].semanticLabel,
          'Set 1, last time 80 kilograms times 8, drop to 65 kilograms times 6, '
          'today 80 kilograms times 8, drop to 100 kilograms times 10, '
          'drop to 60 kilograms times 6, done',
        );
        expect(rows[1].lastTimeLabel, '80 × 7');
        expect(rows[1].isCurrent, isTrue);

        final dropModeRows = buildSetTableRows(
          progress: progress,
          currentSet: 1,
          history: history,
          currentSessionId: 'curr-1',
          dropTargetMainClientId: 'm1',
        );
        expect(dropModeRows[0].isCurrent, isTrue);
        expect(dropModeRows[0].isAddingDrop, isTrue);
        expect(dropModeRows[0].todayLabel, '80 × 8 → 100 × 10 → 60 × 6 → now');
        expect(dropModeRows[0].todayParts, [
          '80 × 8',
          '100 × 10',
          '60 × 6',
          'now',
        ]);
        expect(dropModeRows[0].semanticLabel, endsWith(', adding a drop'));
        expect(dropModeRows[1].isCurrent, isFalse);
        expect(dropModeRows[2].isCurrent, isFalse);
      },
    );
  });
}
