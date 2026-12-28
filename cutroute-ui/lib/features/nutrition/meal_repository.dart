import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api_client.dart';
import 'nutrition_models.dart';

abstract class MealRepository {
  Future<List<Meal>> listForDate(String date);
  Future<DailySummary> summaryForDate(String date);
  Future<List<DailyMealTotal>> getDaily({required int days});
  Future<List<Meal>> recent({int limit = 5});
  Future<Meal> create(MealDraft draft);
  Future<Meal> update(String id, Map<String, dynamic> fields);
  Future<void> delete(String id);
  Future<MealEstimate> estimate({
    String? text,
    Uint8List? imageBytes,
    String? mimeType,
    CancelToken? cancelToken,
  });
}

class DefaultMealRepository implements MealRepository {
  static const Duration estimateTimeout = Duration(seconds: 45);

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
  Future<List<DailyMealTotal>> getDaily({required int days}) async {
    final res = await _client.getJson(
      '/api/meals/daily',
      query: {'days': days},
    );
    final data = res['data'] as List? ?? const [];
    return data
        .map(
          (item) =>
              DailyMealTotal.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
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

  @override
  Future<MealEstimate> estimate({
    String? text,
    Uint8List? imageBytes,
    String? mimeType,
    CancelToken? cancelToken,
  }) async {
    final trimmed = text?.trim();
    final body = <String, dynamic>{
      'text': (trimmed == null || trimmed.isEmpty) ? null : trimmed,
      'image_base64': imageBytes == null ? null : base64Encode(imageBytes),
      'mime_type': mimeType,
    };
    final res = await _client.postJson(
      '/api/meals/estimate',
      body,
      cancelToken: cancelToken,
      timeout: estimateTimeout,
    );
    return MealEstimate.fromJson(res);
  }
}

final mealRepositoryProvider = Provider<MealRepository>((ref) {
  return DefaultMealRepository(client: ref.watch(apiClientProvider));
});
