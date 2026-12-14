import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api_client.dart';
import 'nutrition_models.dart';

abstract class MealRepository {
  Future<List<Meal>> listForDate(String date);
  Future<DailySummary> summaryForDate(String date);
  Future<List<Meal>> recent({int limit = 5});
  Future<Meal> create(MealDraft draft);
  Future<Meal> update(String id, Map<String, dynamic> fields);
  Future<void> delete(String id);
}

class DefaultMealRepository implements MealRepository {
  final ApiClient _client;

  DefaultMealRepository({required ApiClient client}) : _client = client;

  @override
  Future<List<Meal>> listForDate(String date) async {
    final res = await _client.getJson('/api/meals', query: {'date': date});
    final data = res['data'] as List? ?? const [];
    return data
        .map((item) => Meal.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  @override
  Future<DailySummary> summaryForDate(String date) async {
    final res = await _client.getJson(
      '/api/meals/summary',
      query: {'date': date},
    );
    return DailySummary.fromJson(res);
  }

  @override
  Future<List<Meal>> recent({int limit = 5}) async {
    final res = await _client.getJson(
      '/api/meals/recent',
      query: {'limit': limit},
    );
    final data = res['data'] as List? ?? const [];
    return data
        .map((item) => Meal.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  @override
  Future<Meal> create(MealDraft draft) async {
    final createdJson = await _client.postJson(
      '/api/meals',
      draft.toCreateJson(),
    );
    final created = Meal.fromJson(createdJson);
    if (!draft.matchesCreatedMeal(created)) {
      final updatedJson = await _client.putJson(
        '/api/meals/${created.id}',
        draft.toFullUpdateJson(),
      );
      return Meal.fromJson(updatedJson);
    }
    return created;
  }

  @override
  Future<Meal> update(String id, Map<String, dynamic> fields) async {
    final res = await _client.putJson('/api/meals/$id', fields);
    return Meal.fromJson(res);
  }

  @override
  Future<void> delete(String id) => _client.delete('/api/meals/$id');
}

final mealRepositoryProvider = Provider<MealRepository>((ref) {
  return DefaultMealRepository(client: ref.watch(apiClientProvider));
});
