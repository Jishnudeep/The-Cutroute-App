import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api_client.dart';
import 'lift_models.dart';

abstract class LiftRepository {
  Future<List<LiftHistoryPoint>> history(String exerciseId, {int limit = 500});
  Future<List<LiftListItem>> lifts();
}

class DefaultLiftRepository implements LiftRepository {
  final ApiClient _client;

  DefaultLiftRepository({required ApiClient client}) : _client = client;

  @override
  Future<List<LiftHistoryPoint>> history(
    String exerciseId, {
    int limit = 500,
  }) async {
    final res = await _client.getJson(
      '/api/exercises/$exerciseId/history',
      query: {'limit': limit},
    );
    final data = res['data'] as List? ?? const [];
    return data
        .map((item) => LiftHistoryPoint.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<LiftListItem>> lifts() async {
    final res = await _client.getJson('/api/exercises/lifts');
    final data = res['data'] as List? ?? const [];
    return data
        .map(
          (item) =>
              LiftListItem.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }
}

final liftRepositoryProvider = Provider<LiftRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return DefaultLiftRepository(client: client);
});
