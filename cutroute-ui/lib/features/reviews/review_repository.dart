import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api_client.dart';
import 'review_models.dart';

abstract class ReviewRepository {
  Future<List<Review>> list({int days = 30});
  Future<ReviewQuota> quota();
  Future<Review> create({
    required ReviewType type,
    required String date,
    bool redo = false,
  });
}

class DefaultReviewRepository implements ReviewRepository {
  static const Duration _createTimeout = Duration(seconds: 25);

  final ApiClient _client;

  DefaultReviewRepository({required ApiClient client}) : _client = client;

  @override
  Future<List<Review>> list({int days = 30}) async {
    final res = await _client.getJson('/api/reviews', query: {'days': days});
    final data = res['data'] as List? ?? const [];
    return data
        .map((item) => Review.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  @override
  Future<ReviewQuota> quota() async {
    final res = await _client.getJson('/api/reviews/quota');
    return ReviewQuota.fromJson(res);
  }

  @override
  Future<Review> create({
    required ReviewType type,
    required String date,
    bool redo = false,
  }) async {
    final res = await _client.postJson('/api/reviews', {
      'review_type': type.wire,
      'date': date,
      'redo': redo,
    }, timeout: _createTimeout);
    return Review.fromJson(res);
  }
}

final reviewRepositoryProvider = Provider<ReviewRepository>((ref) {
  return DefaultReviewRepository(client: ref.watch(apiClientProvider));
});
