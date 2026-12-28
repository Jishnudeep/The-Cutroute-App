import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';

class MockApiClient extends Mock implements ApiClient {}

void main() {
  group('DefaultWorkoutRepository', () {
    late MockApiClient mockClient;
    late DefaultWorkoutRepository repository;

    setUp(() {
      mockClient = MockApiClient();
      repository = DefaultWorkoutRepository(client: mockClient);
    });

    test(
      'start posts client_id and routine_id to /api/workouts/start',
      () async {
        when(
          () => mockClient.postJson('/api/workouts/start', {
            'routine_id': 'r-1',
            'client_id': 'c-start-1',
          }),
        ).thenAnswer(
          (_) async => {
            'id': 'sess-1',
            'routine_id': 'r-1',
            'client_id': 'c-start-1',
            'start_time': '2026-05-01T10:00:00.000Z',
            'status': 'in_progress',
            'local_date': '2026-05-01',
            'sets': [],
          },
        );

        final session = await repository.start(
          routineId: 'r-1',
          clientId: 'c-start-1',
        );

        expect(session.id, 'sess-1');
        expect(session.status, 'in_progress');
        verify(
          () => mockClient.postJson('/api/workouts/start', {
            'routine_id': 'r-1',
            'client_id': 'c-start-1',
          }),
        ).called(1);
      },
    );

    test(
      'logSet posts client_id and set details to /api/workouts/{id}/sets and reads server id',
      () async {
        final set = LoggedSet(
          clientId: 'c-set-99',
          exerciseId: 'ex-1',
          setNumber: 1,
          reps: 10,
          weightKg: 50.0,
          restSeconds: 60,
          completed: true,
        );

        expect(set.toJson().containsKey('id'), isFalse);
        const setWithId = LoggedSet(
          id: 'srv-set-1',
          clientId: 'c-set-99',
          exerciseId: 'ex-1',
          setNumber: 1,
          reps: 10,
          weightKg: 50.0,
        );
        expect(setWithId.toJson().containsKey('id'), isFalse);

        when(
          () => mockClient.postJson('/api/workouts/sess-1/sets', set.toJson()),
        ).thenAnswer(
          (_) async => {
            'id': 'set-id-1',
            'session_id': 'sess-1',
            'client_id': 'c-set-99',
            'exercise_id': 'ex-1',
            'exercise_name': 'Bench Press',
            'set_number': 1,
            'reps': 10,
            'weight_kg': 50.0,
            'rest_seconds': 60,
            'completed': true,
          },
        );

        final logged = await repository.logSet('sess-1', set);

        expect(logged.id, 'set-id-1');
        expect(logged.clientId, 'c-set-99');
        expect(logged.reps, 10);
        expect(logged.weightKg, 50.0);
        verify(
          () => mockClient.postJson('/api/workouts/sess-1/sets', set.toJson()),
        ).called(1);
      },
    );

    test(
      'updateSet patches weight_kg and reps to /api/workouts/{id}/sets/{setId}',
      () async {
        when(
          () => mockClient.patchJson('/api/workouts/sess-1/sets/set-id-1', {
            'weight_kg': 82.5,
            'reps': 9,
          }),
        ).thenAnswer(
          (_) async => {
            'id': 'set-id-1',
            'session_id': 'sess-1',
            'client_id': 'c-set-99',
            'exercise_id': 'ex-1',
            'set_number': 2,
            'reps': 9,
            'weight_kg': 82.5,
            'rest_seconds': 60,
            'completed': true,
          },
        );

        final updated = await repository.updateSet(
          'sess-1',
          'set-id-1',
          weightKg: 82.5,
          reps: 9,
        );

        expect(updated.id, 'set-id-1');
        expect(updated.clientId, 'c-set-99');
        expect(updated.setNumber, 2);
        expect(updated.weightKg, 82.5);
        expect(updated.reps, 9);
        verify(
          () => mockClient.patchJson('/api/workouts/sess-1/sets/set-id-1', {
            'weight_kg': 82.5,
            'reps': 9,
          }),
        ).called(1);
      },
    );

    test(
      'deleteSet sends DELETE to /api/workouts/{id}/sets/{setId} and parses list',
      () async {
        when(
          () => mockClient.deleteJson('/api/workouts/sess-1/sets/set-id-2'),
        ).thenAnswer(
          (_) async => [
            {
              'id': 'set-id-1',
              'client_id': 'c-1',
              'exercise_id': 'ex-1',
              'set_number': 1,
              'reps': 10,
              'weight_kg': 80.0,
              'completed': true,
            },
            {
              'id': 'set-id-3',
              'client_id': 'c-3',
              'exercise_id': 'ex-1',
              'set_number': 2,
              'reps': 8,
              'weight_kg': 80.0,
              'completed': true,
            },
          ],
        );

        final remaining = await repository.deleteSet('sess-1', 'set-id-2');

        expect(remaining, hasLength(2));
        expect(remaining[0].id, 'set-id-1');
        expect(remaining[0].setNumber, 1);
        expect(remaining[1].id, 'set-id-3');
        expect(remaining[1].setNumber, 2);
        verify(
          () => mockClient.deleteJson('/api/workouts/sess-1/sets/set-id-2'),
        ).called(1);
      },
    );

    test('active returns null when server returns null body', () async {
      when(
        () => mockClient.getJson('/api/workouts/active'),
      ).thenAnswer((_) async => {'data': null});

      final active = await repository.active();
      expect(active, isNull);
    });

    test('active returns WorkoutSession when active workout exists', () async {
      when(() => mockClient.getJson('/api/workouts/active')).thenAnswer(
        (_) async => {
          'id': 'sess-active',
          'start_time': '2026-05-01T10:00:00.000Z',
          'status': 'in_progress',
          'local_date': '2026-05-01',
          'sets': [],
        },
      );

      final active = await repository.active();
      expect(active, isNotNull);
      expect(active!.id, 'sess-active');
      expect(active.status, 'in_progress');
    });

    test('previous returns null when server returns null body', () async {
      when(
        () => mockClient.getJson('/api/exercises/ex-1/previous'),
      ).thenAnswer((_) async => {'data': null});

      final prev = await repository.previous('ex-1');
      expect(prev, isNull);
    });

    test(
      'previous returns PreviousSets when previous performance exists',
      () async {
        when(
          () => mockClient.getJson('/api/exercises/ex-1/previous'),
        ).thenAnswer(
          (_) async => {
            'local_date': '2026-04-20',
            'sets': [
              {'set_number': 1, 'reps': 12, 'weight_kg': 40.0},
            ],
          },
        );

        final prev = await repository.previous('ex-1');
        expect(prev, isNotNull);
        expect(prev!.localDate, '2026-04-20');
        expect(prev.sets.length, 1);
        expect(prev.sets.first.reps, 12);
      },
    );

    test(
      'finish puts to /api/workouts/{id}/finish and returns FinishResult',
      () async {
        when(
          () => mockClient.putJson('/api/workouts/sess-1/finish', null),
        ).thenAnswer(
          (_) async => {
            'session': {
              'id': 'sess-1',
              'start_time': '2026-05-01T10:00:00.000Z',
              'end_time': '2026-05-01T10:50:00.000Z',
              'status': 'completed',
              'local_date': '2026-05-01',
              'duration_minutes': 50,
              'sets': [],
            },
            'sets_logged': 10,
            'duration_minutes': 50,
            'muscle_groups': ['chest', 'triceps'],
          },
        );

        final finish = await repository.finish('sess-1');
        expect(finish.setsLogged, 10);
        expect(finish.durationMinutes, 50);
        expect(finish.muscleGroups, [MuscleGroup.chest, MuscleGroup.triceps]);
      },
    );

    test('discard calls delete on /api/workouts/{id}', () async {
      when(
        () => mockClient.delete('/api/workouts/sess-1'),
      ).thenAnswer((_) async => {});

      await repository.discard('sess-1');
      verify(() => mockClient.delete('/api/workouts/sess-1')).called(1);
    });

    test(
      'submitFeedback posts rpe and note to /api/workouts/{id}/feedback',
      () async {
        when(
          () => mockClient.postJson('/api/workouts/sess-1/feedback', {
            'rpe': 8,
            'private_note': 'Great workout',
          }),
        ).thenAnswer(
          (_) async => {
            'id': 'fb-1',
            'session_id': 'sess-1',
            'rpe': 8,
            'rpe_descriptor': 'Vigorous',
            'affected_muscle_groups': ['chest'],
          },
        );

        await repository.submitFeedback('sess-1', 8, 'Great workout');
        verify(
          () => mockClient.postJson('/api/workouts/sess-1/feedback', {
            'rpe': 8,
            'private_note': 'Great workout',
          }),
        ).called(1);
      },
    );

    test('recovery gets /api/workouts/recovery and parses list', () async {
      when(() => mockClient.getJson('/api/workouts/recovery')).thenAnswer(
        (_) async => {
          'data': [
            {
              'muscle_group': 'chest',
              'recovery_pct': 75.0,
              'base_recovery_hours': 48,
              'effective_recovery_hours': 48.0,
            },
          ],
        },
      );

      final list = await repository.recovery();
      expect(list.length, 1);
      expect(list.first.muscleGroup, MuscleGroup.chest);
      expect(list.first.recoveryPct, 75.0);
    });

    test(
      'calendar gets /api/workouts/calendar with month query and parses dates',
      () async {
        when(
          () => mockClient.getJson(
            '/api/workouts/calendar',
            query: {'month': '2026-05'},
          ),
        ).thenAnswer(
          (_) async => {
            'dates': ['2026-05-01', '2026-05-03'],
          },
        );

        final dates = await repository.calendar('2026-05');
        expect(dates.length, 2);
        expect(dates[0], DateTime.parse('2026-05-01'));
        expect(dates[1], DateTime.parse('2026-05-03'));
      },
    );
  });
}
