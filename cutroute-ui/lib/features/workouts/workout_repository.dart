import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api_client.dart';
import 'workout_models.dart';

abstract class WorkoutRepository {
  Future<WorkoutSession> start({String? routineId, required String clientId});
  Future<WorkoutSession?> active();
  Future<LoggedSet> logSet(String sessionId, LoggedSet set);
  Future<LoggedSet> updateSet(
    String sessionId,
    String setId, {
    required double weightKg,
    required int reps,
  });
  Future<List<LoggedSet>> deleteSet(String sessionId, String setId);
  Future<FinishResult> finish(String sessionId);
  Future<void> discard(String sessionId);
  Future<PreviousSets?> previous(String exerciseId);
  Future<void> submitFeedback(String sessionId, int rpe, String? note);
  Future<List<MuscleRecovery>> recovery();
  Future<List<DateTime>> calendar(String month);
  Future<List<WorkoutSession>> history({int days = 62, String? month});
  Future<WorkoutDetail> detail(String id);
  Future<WorkoutStats> stats({int weeks = 52});
}

class DefaultWorkoutRepository implements WorkoutRepository {
  final ApiClient _client;

  DefaultWorkoutRepository({required ApiClient client}) : _client = client;

  @override
  Future<WorkoutSession> start({
    String? routineId,
    required String clientId,
  }) async {
    final res = await _client.postJson('/api/workouts/start', {
      'routine_id': ?routineId,
      'client_id': clientId,
    });
    return WorkoutSession.fromJson(res);
  }

  @override
  Future<WorkoutSession?> active() async {
    final res = await _client.getJson('/api/workouts/active');
    final data = res['data'] ?? (res.containsKey('id') ? res : null);
    if (data == null) return null;
    return WorkoutSession.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<LoggedSet> logSet(String sessionId, LoggedSet set) async {
    final res = await _client.postJson(
      '/api/workouts/$sessionId/sets',
      set.toJson(),
    );
    return LoggedSet.fromJson(res);
  }

  @override
  Future<LoggedSet> updateSet(
    String sessionId,
    String setId, {
    required double weightKg,
    required int reps,
  }) async {
    final res = await _client.patchJson(
      '/api/workouts/$sessionId/sets/$setId',
      {'weight_kg': weightKg, 'reps': reps},
    );
    return LoggedSet.fromJson(res);
  }

  @override
  Future<List<LoggedSet>> deleteSet(String sessionId, String setId) async {
    final res = await _client.deleteJson(
      '/api/workouts/$sessionId/sets/$setId',
    );
    if (res is! List) {
      throw const FormatException('Expected a list of remaining sets');
    }
    return res
        .map(
          (item) => LoggedSet.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  @override
  Future<FinishResult> finish(String sessionId) async {
    final res = await _client.putJson('/api/workouts/$sessionId/finish', null);
    return FinishResult.fromJson(res);
  }

  @override
  Future<void> discard(String sessionId) async {
    await _client.delete('/api/workouts/$sessionId');
  }

  @override
  Future<PreviousSets?> previous(String exerciseId) async {
    final res = await _client.getJson('/api/exercises/$exerciseId/previous');
    final data = res['data'] ?? (res.containsKey('local_date') ? res : null);
    if (data == null) return null;
    return PreviousSets.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<void> submitFeedback(String sessionId, int rpe, String? note) async {
    await _client.postJson('/api/workouts/$sessionId/feedback', {
      'rpe': rpe,
      'private_note': ?note,
    });
  }

  @override
  Future<List<MuscleRecovery>> recovery() async {
    final res = await _client.getJson('/api/workouts/recovery');
    final data = res['data'] as List? ?? [];
    return data
        .map((item) => MuscleRecovery.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<DateTime>> calendar(String month) async {
    final res = await _client.getJson(
      '/api/workouts/calendar',
      query: {'month': month},
    );
    final dates = res['dates'] as List? ?? [];
    return dates.map((d) => DateTime.parse(d as String)).toList();
  }

  @override
  Future<List<WorkoutSession>> history({int days = 62, String? month}) async {
    final res = await _client.getJson(
      '/api/workouts/history',
      query: month != null ? {'month': month} : {'days': days},
    );
    final data = res['data'] as List? ?? const [];
    return data
        .map((item) => WorkoutSession.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<WorkoutDetail> detail(String id) async {
    final res = await _client.getJson('/api/workouts/$id');
    return WorkoutDetail.fromJson(res);
  }

  @override
  Future<WorkoutStats> stats({int weeks = 52}) async {
    final res = await _client.getJson(
      '/api/workouts/stats',
      query: {'weeks': weeks},
    );
    return WorkoutStats.fromJson(res);
  }
}

final workoutRepositoryProvider = Provider<WorkoutRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return DefaultWorkoutRepository(client: client);
});
