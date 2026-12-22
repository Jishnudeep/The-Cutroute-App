import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import 'weight_logic.dart';
import 'weight_models.dart';

abstract class WeightRepository {
  Future<WeightTrend> getTrend();

  /// Returns null when the user has no weigh-ins yet (404).
  Future<WeightLogEntry?> getLatest();

  Future<WeightLogEntry> logWeight({
    required double weightKg,
    required String date,
  });
}

class DefaultWeightRepository implements WeightRepository {
  final ApiClient _client;

  DefaultWeightRepository({required ApiClient client}) : _client = client;

  @override
  Future<WeightTrend> getTrend() async {
    final json = await _client.getJson('/api/weight/trend');
    return WeightTrend.fromJson(json);
  }

  @override
  Future<WeightLogEntry?> getLatest() async {
    try {
      final json = await _client.getJson('/api/weight/latest');
      return WeightLogEntry.fromJson(json);
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  @override
  Future<WeightLogEntry> logWeight({
    required double weightKg,
    required String date,
  }) async {
    final json = await _client.postJson('/api/weight', {
      'weight_kg': roundWeightKg(weightKg),
      'date': date,
    });
    return WeightLogEntry.fromJson(json);
  }
}

final weightRepositoryProvider = Provider<WeightRepository>((ref) {
  return DefaultWeightRepository(client: ref.watch(apiClientProvider));
});
