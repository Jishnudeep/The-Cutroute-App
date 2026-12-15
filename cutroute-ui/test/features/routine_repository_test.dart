import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/routines/routine_repository.dart';

class MockApiClient extends Mock implements ApiClient {}

void main() {
  group('DefaultRoutineRepository', () {
    late MockApiClient mockClient;
    late DefaultRoutineRepository repository;

    setUp(() {
      mockClient = MockApiClient();
      repository = DefaultRoutineRepository(client: mockClient);
    });

    test('list calls /api/routines and returns list of routines', () async {
      when(() => mockClient.getJson('/api/routines')).thenAnswer(
        (_) async => {
          'data': [
            {'id': 'r-1', 'name': 'Legs', 'exercises': []},
          ],
        },
      );

      final routines = await repository.list();
      expect(routines.length, 1);
      expect(routines.first.id, 'r-1');
      expect(routines.first.name, 'Legs');
    });

    test(
      'create posts RoutineDraft to /api/routines and returns Routine',
      () async {
        final draft = RoutineDraft(
          name: 'Leg Day',
          notes: 'Squats focus',
          exercises: [
            RoutineExerciseDraft(
              exerciseId: 'ex-squat',
              sortOrder: 1,
              targetSets: 4,
              targetRepsMin: 6,
              targetRepsMax: 8,
              startWeightKg: 100.0,
            ),
          ],
        );

        when(
          () => mockClient.postJson('/api/routines', draft.toJson()),
        ).thenAnswer(
          (_) async => {
            'id': 'new-r-id',
            'name': 'Leg Day',
            'notes': 'Squats focus',
            'exercises': [
              {
                'id': 're-1',
                'exercise_id': 'ex-squat',
                'name': 'Barbell Squat',
                'muscle_group': 'quads',
                'sort_order': 1,
                'target_sets': 4,
                'target_reps_min': 6,
                'target_reps_max': 8,
                'start_weight_kg': 100.0,
              },
            ],
          },
        );

        final routine = await repository.create(draft);
        expect(routine.id, 'new-r-id');
        expect(routine.name, 'Leg Day');
        expect(routine.exercises.length, 1);
        expect(routine.exercises.first.muscleGroup, MuscleGroup.quads);
      },
    );

    test(
      'searchExercises queries /api/exercises with q and returns exercises',
      () async {
        when(
          () => mockClient.getJson('/api/exercises', query: {'q': 'incline'}),
        ).thenAnswer(
          (_) async => {
            'data': [
              {
                'id': 'ex-inc',
                'name': 'Incline DB Press',
                'muscle_group': 'chest',
              },
            ],
          },
        );

        final exercises = await repository.searchExercises('incline');
        expect(exercises.length, 1);
        expect(exercises.first.id, 'ex-inc');
        expect(exercises.first.muscleGroup, MuscleGroup.chest);
      },
    );

    test('createExercise posts name and group.key to /api/exercises', () async {
      when(
        () => mockClient.postJson('/api/exercises', {
          'name': 'Face Pull',
          'muscle_group': 'rear_delts',
        }),
      ).thenAnswer(
        (_) async => {
          'id': 'ex-fp',
          'name': 'Face Pull',
          'muscle_group': 'rear_delts',
        },
      );

      final exercise = await repository.createExercise(
        'Face Pull',
        MuscleGroup.rearDelts,
      );

      expect(exercise.id, 'ex-fp');
      expect(exercise.name, 'Face Pull');
      expect(exercise.muscleGroup, MuscleGroup.rearDelts);
      verify(
        () => mockClient.postJson('/api/exercises', {
          'name': 'Face Pull',
          'muscle_group': 'rear_delts',
        }),
      ).called(1);
    });
  });
}
