import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/workouts/workout_models.dart';

void main() {
  group('MuscleGroup', () {
    test(
      'parses rear_delts to rearDelts and returns correct key and label',
      () {
        final mg = MuscleGroup.fromKey('rear_delts');
        expect(mg, MuscleGroup.rearDelts);
        expect(mg.key, 'rear_delts');
        expect(mg.label, 'Rear delts');
      },
    );

    test('all 16 muscle groups parse from their keys', () {
      final keys = [
        'chest',
        'back',
        'lats',
        'traps',
        'shoulders',
        'rear_delts',
        'lower_back',
        'glutes',
        'quads',
        'hamstrings',
        'biceps',
        'triceps',
        'forearms',
        'abs',
        'obliques',
        'calves',
      ];
      for (final key in keys) {
        expect(MuscleGroup.fromKey(key).key, key);
      }
      expect(MuscleGroup.values.length, 16);
    });

    test('unknown muscle key throws FormatException', () {
      expect(() => MuscleGroup.fromKey('forehead'), throwsFormatException);
    });
  });

  group('Routine and Exercise Models Round-trip', () {
    test(
      'Exercise parses fromJson and serializes toJson matching contract',
      () {
        final json = {
          'id': 'ex-1',
          'name': 'Incline DB Press',
          'muscle_group': 'chest',
          'equipment': 'dumbbell',
        };

        final exercise = Exercise.fromJson(json);
        expect(exercise.id, 'ex-1');
        expect(exercise.name, 'Incline DB Press');
        expect(exercise.muscleGroup, MuscleGroup.chest);
        expect(exercise.equipment, 'dumbbell');

        final serialized = exercise.toJson();
        expect(serialized['id'], 'ex-1');
        expect(serialized['name'], 'Incline DB Press');
        expect(serialized['muscle_group'], 'chest');
        expect(serialized['equipment'], 'dumbbell');
      },
    );

    test('RoutineExercise round-trips correctly', () {
      final json = {
        'id': 're-1',
        'exercise_id': 'ex-1',
        'name': 'Rear Delt Flyes',
        'muscle_group': 'rear_delts',
        'sort_order': 2,
        'target_sets': 3,
        'target_reps_min': 10,
        'target_reps_max': 12,
        'start_weight_kg': 14.0,
      };

      final re = RoutineExercise.fromJson(json);
      expect(re.id, 're-1');
      expect(re.exerciseId, 'ex-1');
      expect(re.name, 'Rear Delt Flyes');
      expect(re.muscleGroup, MuscleGroup.rearDelts);
      expect(re.sortOrder, 2);
      expect(re.targetSets, 3);
      expect(re.targetRepsMin, 10);
      expect(re.targetRepsMax, 12);
      expect(re.startWeightKg, 14.0);

      final out = re.toJson();
      expect(out['muscle_group'], 'rear_delts');
      expect(out['start_weight_kg'], 14.0);
    });

    test('Routine round-trips correctly with nested exercises', () {
      final json = {
        'id': 'r-1',
        'name': 'Push Day',
        'notes': 'Heavy pressing',
        'exercises': [
          {
            'id': 're-1',
            'exercise_id': 'ex-1',
            'name': 'Incline DB Press',
            'muscle_group': 'chest',
            'sort_order': 1,
            'target_sets': 4,
            'target_reps_min': 8,
            'target_reps_max': 10,
            'start_weight_kg': 32.0,
          },
        ],
      };

      final routine = Routine.fromJson(json);
      expect(routine.id, 'r-1');
      expect(routine.name, 'Push Day');
      expect(routine.notes, 'Heavy pressing');
      expect(routine.exercises.length, 1);
      expect(routine.exercises.first.muscleGroup, MuscleGroup.chest);

      final out = routine.toJson();
      expect(out['name'], 'Push Day');
      expect((out['exercises'] as List).length, 1);
    });
  });

  group('Workout Models Round-trip', () {
    test('LoggedSet parses and serializes with client_id', () {
      final json = {
        'client_id': 'c-set-1',
        'exercise_id': 'ex-1',
        'set_number': 1,
        'reps': 10,
        'weight_kg': 60.0,
        'rest_seconds': 60,
        'completed': true,
      };

      final set = LoggedSet.fromJson(json);
      expect(set.clientId, 'c-set-1');
      expect(set.exerciseId, 'ex-1');
      expect(set.setNumber, 1);
      expect(set.reps, 10);
      expect(set.weightKg, 60.0);
      expect(set.restSeconds, 60);
      expect(set.completed, isTrue);

      final out = set.toJson();
      expect(out['client_id'], 'c-set-1');
      expect(out['weight_kg'], 60.0);
    });

    test('WorkoutSession parses and serializes correctly', () {
      final json = {
        'id': 's-1',
        'routine_id': 'r-1',
        'start_time': '2026-05-01T10:00:00.000Z',
        'end_time': '2026-05-01T10:45:00.000Z',
        'status': 'completed',
        'local_date': '2026-05-01',
        'duration_minutes': 45,
        'sets': [
          {
            'client_id': 'c-1',
            'exercise_id': 'ex-1',
            'set_number': 1,
            'reps': 8,
            'weight_kg': 70.0,
            'rest_seconds': 90,
            'completed': true,
          },
        ],
      };

      final session = WorkoutSession.fromJson(json);
      expect(session.id, 's-1');
      expect(session.routineId, 'r-1');
      expect(session.status, 'completed');
      expect(session.localDate, '2026-05-01');
      expect(session.durationMinutes, 45);
      expect(session.sets.length, 1);
      expect(session.sets.first.weightKg, 70.0);

      final out = session.toJson();
      expect(out['local_date'], '2026-05-01');
      expect((out['sets'] as List).length, 1);
    });

    test('PreviousSets parses correctly', () {
      final json = {
        'local_date': '2026-04-28',
        'sets': [
          {'set_number': 1, 'reps': 10, 'weight_kg': 20.0},
          {'set_number': 2, 'reps': 8, 'weight_kg': 22.5},
        ],
      };

      final prev = PreviousSets.fromJson(json);
      expect(prev.localDate, '2026-04-28');
      expect(prev.sets.length, 2);
      expect(prev.sets[1].weightKg, 22.5);
    });

    test('FinishResult round-trips with muscle_groups list', () {
      final json = {
        'session': {
          'id': 's-1',
          'routine_id': 'r-1',
          'start_time': '2026-05-01T10:00:00.000Z',
          'end_time': '2026-05-01T10:50:00.000Z',
          'status': 'completed',
          'local_date': '2026-05-01',
          'duration_minutes': 50,
          'sets': [],
        },
        'sets_logged': 12,
        'duration_minutes': 50,
        'muscle_groups': ['chest', 'rear_delts', 'triceps'],
      };

      final res = FinishResult.fromJson(json);
      expect(res.setsLogged, 12);
      expect(res.durationMinutes, 50);
      expect(res.muscleGroups, [
        MuscleGroup.chest,
        MuscleGroup.rearDelts,
        MuscleGroup.triceps,
      ]);

      final out = res.toJson();
      expect(out['muscle_groups'], ['chest', 'rear_delts', 'triceps']);
    });
  });
}
