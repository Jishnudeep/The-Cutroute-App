import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api_client.dart';
import '../../core/models/muscle_group.dart';
import 'routine_models.dart';

abstract class RoutineRepository {
  Future<List<Routine>> list();
  Future<Routine> create(RoutineDraft draft);
  Future<Routine> update(String id, RoutineDraft draft);
  Future<void> delete(String id);
  Future<List<Exercise>> searchExercises(String q);
  Future<Exercise> createExercise(String name, MuscleGroup group);
}

class DefaultRoutineRepository implements RoutineRepository {
  final ApiClient _client;

  DefaultRoutineRepository({required ApiClient client}) : _client = client;

  @override
  Future<List<Routine>> list() async {
    final res = await _client.getJson('/api/routines');
    final data = res['data'] as List? ?? [];
    return data
        .map((item) => Routine.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Routine> create(RoutineDraft draft) async {
    final res = await _client.postJson('/api/routines', draft.toJson());
    return Routine.fromJson(res);
  }

  @override
  Future<Routine> update(String id, RoutineDraft draft) async {
    final res = await _client.putJson(
      '/api/routines/$id',
      draft.toUpdateJson(),
    );
    return Routine.fromJson(res);
  }

  @override
  Future<void> delete(String id) => _client.delete('/api/routines/$id');

  @override
  Future<List<Exercise>> searchExercises(String q) async {
    final res = await _client.getJson('/api/exercises', query: {'q': q});
    final data = res['data'] as List? ?? [];
    return data
        .map((item) => Exercise.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Exercise> createExercise(String name, MuscleGroup group) async {
    final res = await _client.postJson('/api/exercises', {
      'name': name,
      'muscle_group': group.key,
    });
    return Exercise.fromJson(res);
  }
}

final routineRepositoryProvider = Provider<RoutineRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return DefaultRoutineRepository(client: client);
});
