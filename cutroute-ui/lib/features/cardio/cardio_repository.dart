import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/utils/uuid.dart';
import 'cardio_models.dart';

abstract class CardioRepository {
  Future<List<CardioSession>> listSessions({int days = 31});
  Future<CardioSession> createSession(
    CardioSessionDraft draft, {
    void Function(String newId)? onIdRotated,
  });
  Future<void> deleteSession(String id);
  Future<List<StepDay>> listSteps({int days = 8});
  Future<StepDay> saveSteps({required int stepCount, required String date});
}

class DefaultCardioRepository implements CardioRepository {
  final ApiClient _client;

  DefaultCardioRepository({required ApiClient client}) : _client = client;

  @override
  Future<List<CardioSession>> listSessions({int days = 31}) async {
    final res = await _client.getJson(
      '/api/cardio/sessions',
      query: {'days': days},
    );
    final data = res['data'] as List? ?? const [];
    return data
        .map(
          (item) =>
              CardioSession.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  @override
  Future<CardioSession> createSession(
    CardioSessionDraft draft, {
    void Function(String newId)? onIdRotated,
  }) async {
    final createdJson = await _client.postJson(
      '/api/cardio/sessions',
      draft.toCreateJson(),
    );
    final created = CardioSession.fromJson(createdJson);
    if (!draft.matchesCreatedSession(created)) {
      try {
        await deleteSession(created.id);
      } on ApiException catch (e) {
        if (e.statusCode != 404) rethrow;
      }
      final newId = generateUuidV4();
      onIdRotated?.call(newId);
      final retriedJson = await _client.postJson(
        '/api/cardio/sessions',
        draft.withNewId(newId).toCreateJson(),
      );
      return CardioSession.fromJson(retriedJson);
    }
    return created;
  }

  @override
  Future<void> deleteSession(String id) =>
      _client.delete('/api/cardio/sessions/$id');

  @override
  Future<List<StepDay>> listSteps({int days = 8}) async {
    final res = await _client.getJson(
      '/api/cardio/steps',
      query: {'days': days},
    );
    final data = res['data'] as List? ?? const [];
    return data
        .map((item) => StepDay.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  @override
  Future<StepDay> saveSteps({
    required int stepCount,
    required String date,
  }) async {
    final res = await _client.postJson('/api/cardio/steps', {
      'step_count': stepCount,
      'date': date,
    });
    return StepDay.fromJson(res);
  }
}

final cardioRepositoryProvider = Provider<CardioRepository>((ref) {
  return DefaultCardioRepository(client: ref.watch(apiClientProvider));
});
