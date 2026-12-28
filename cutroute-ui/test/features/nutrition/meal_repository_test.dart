import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/features/nutrition/meal_repository.dart';
import 'package:cutroute/features/nutrition/nutrition_models.dart';
import '../../test_utils/fake_backend.dart';

void main() {
  late FakeBackend backend;
  late DefaultMealRepository repo;

  setUp(() {
    backend = FakeBackend([
      FakeUser(
        email: 'a@example.com',
        accessToken: 'tok-a',
        targets: {
          'daily_calorie_target': 2000,
          'daily_protein_target_g': 150,
          'daily_carbs_target_g': 200,
          'daily_fat_target_g': 65,
        },
      ),
    ]);
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = backend;
    final client = ApiClient(
      dio: dio,
      store: InMemoryTokenStore(
        const Tokens(access: 'tok-a', refresh: 'ref-a'),
      ),
      refresh: (_) async => const Tokens(access: 'tok-a', refresh: 'ref-a'),
      onSignedOut: () {},
      timezone: 'UTC',
    );
    repo = DefaultMealRepository(client: client);
  });

  test(
    'create trims name, rounds to 1 decimal, and does not PUT when server matches',
    () async {
      final saved = await repo.create(
        const MealDraft(
          id: '11111111-1111-4111-8111-111111111111',
          name: '  Greek Yogurt  ',
          calories: 180,
          proteinG: 20.16,
          carbsG: 12.04,
          fatG: 4.56,
          fiberG: null,
          mealType: MealType.snack,
          date: '2026-12-14',
          source: MealSource.manual,
        ),
      );
      expect(saved.name, 'Greek Yogurt');
      expect(saved.proteinG, 20.2);
      expect(saved.carbsG, 12.0);
      expect(saved.fatG, 4.6);
      expect(backend.mealCreateBodies, hasLength(1));
      expect(backend.mealUpdateBodies, isEmpty);
    },
  );

  test(
    'lost-answer story: retry after edited number sends PUT with sent values when 200 returns old row',
    () async {
      const draftId = '22222222-2222-4222-8222-222222222222';
      backend.dropNextMealCreateResponse = true;

      // 1. First try reaches server and saves 300 kcal, but response is lost.
      await expectLater(
        repo.create(
          const MealDraft(
            id: draftId,
            name: 'Oatmeal',
            calories: 300,
            proteinG: 10,
            carbsG: 50,
            fatG: 6,
            mealType: MealType.breakfast,
            date: '2026-12-14',
            source: MealSource.manual,
          ),
        ),
        throwsA(isA<ApiException>()),
      );

      // 2. Person edits calories to 360 and retries with the same UUID.
      final saved = await repo.create(
        const MealDraft(
          id: draftId,
          name: 'Oatmeal',
          calories: 360,
          proteinG: 12,
          carbsG: 55,
          fatG: 6,
          mealType: MealType.breakfast,
          date: '2026-12-14',
          source: MealSource.manual,
        ),
      );

      expect(saved.calories, 360);
      expect(saved.proteinG, 12.0);
      expect(backend.mealCreateBodies, hasLength(2));
      expect(backend.mealUpdateBodies, hasLength(1));
      expect(backend.mealUpdateBodies.single['calories'], 360);

      final list = await repo.listForDate('2026-12-14');
      expect(list, hasLength(1));
      expect(list.single.calories, 360);
    },
  );

  test(
    'summary, recent and partial update / delete work against FakeBackend',
    () async {
      await repo.create(
        const MealDraft(
          id: '33333333-3333-4333-8333-333333333333',
          name: 'Chicken Bowl',
          calories: 560,
          proteinG: 48,
          carbsG: 52,
          fatG: 14,
          fiberG: 8,
          mealType: MealType.lunch,
          date: '2026-12-14',
          source: MealSource.manual,
        ),
      );

      final summary = await repo.summaryForDate('2026-12-14');
      expect(summary.consumed.calories, 560);
      expect(summary.targets?.dailyCalorieTarget, 2000);

      final recent = await repo.recent(limit: 5);
      expect(recent.map((m) => m.name), ['Chicken Bowl']);

      final updated = await repo.update(
        '33333333-3333-4333-8333-333333333333',
        {'calories': 600, 'fiber_g': null},
      );
      expect(updated.calories, 600);
      expect(updated.fiberG, isNull);

      await repo.delete('33333333-3333-4333-8333-333333333333');
      expect(await repo.listForDate('2026-12-14'), isEmpty);

      await expectLater(
        repo.delete('33333333-3333-4333-8333-333333333333'),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 404),
        ),
      );
    },
  );

  test(
    'estimate sends photo body, parses dishes/total/confidence/source, and survives 401 refresh retry',
    () async {
      final refreshDio = Dio(BaseOptions(baseUrl: 'http://test'))
        ..httpClientAdapter = backend;
      final dio = Dio(BaseOptions(baseUrl: 'http://test'))
        ..httpClientAdapter = backend;
      final store = InMemoryTokenStore(
        const Tokens(access: 'tok-a', refresh: 'refresh-tok-a'),
      );
      final client = ApiClient(
        dio: dio,
        store: store,
        refresh: (refresh) async {
          final res = await refreshDio.post<Map<String, dynamic>>(
            '/api/auth/refresh',
            data: {'refresh_token': refresh},
          );
          return Tokens(
            access: res.data!['access_token'] as String,
            refresh: res.data!['refresh_token'] as String,
          );
        },
        onSignedOut: () {},
        timezone: 'UTC',
      );
      final retryRepo = DefaultMealRepository(client: client);
      final photoBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x01]);
      backend.failMealEstimate401Once = true;

      final estimate = await retryRepo.estimate(
        imageBytes: photoBytes,
        mimeType: 'image/jpeg',
      );

      expect(estimate.source, MealSource.photo);
      expect(estimate.confidence, EstimateConfidence.medium);
      expect(estimate.dishes, hasLength(2));
      expect(estimate.total.calories, 535);
      expect(backend.mealEstimateBodies, hasLength(2));
      expect(
        backend.mealEstimateBodies[1]['image_base64'],
        base64Encode(photoBytes),
      );
      expect(backend.mealEstimateBodies[1]['mime_type'], 'image/jpeg');
    },
  );

  test(
    'estimate sets 45s receiveTimeout and sendTimeout on the request without changing Dio defaults',
    () async {
      RequestOptions? capturedOptions;
      final dio = Dio(
        BaseOptions(
          baseUrl: 'http://test',
          connectTimeout: ApiClient.connectTimeout,
          sendTimeout: ApiClient.sendTimeout,
          receiveTimeout: ApiClient.receiveTimeout,
        ),
      );
      dio.httpClientAdapter = _RecordingAdapter((options) async {
        capturedOptions = options;
        return ResponseBody.fromString(
          jsonEncode({
            'dishes': [
              {
                'name': 'Toast',
                'calories': 120,
                'protein_g': 4.0,
                'carbs_g': 20.0,
                'fat_g': 2.0,
              },
            ],
            'total': {
              'calories': 120,
              'protein_g': 4.0,
              'carbs_g': 20.0,
              'fat_g': 2.0,
            },
            'confidence': 'high',
            'source': 'text',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });
      final client = ApiClient(
        dio: dio,
        store: InMemoryTokenStore(
          const Tokens(access: 'tok-a', refresh: 'ref-a'),
        ),
        refresh: (_) async => const Tokens(access: 'tok-a', refresh: 'ref-a'),
        onSignedOut: () {},
        timezone: 'UTC',
      );
      final timeoutRepo = DefaultMealRepository(client: client);

      await timeoutRepo.estimate(text: 'Toast');

      expect(
        DefaultMealRepository.estimateTimeout,
        const Duration(seconds: 45),
      );
      expect(
        capturedOptions?.receiveTimeout,
        DefaultMealRepository.estimateTimeout,
      );
      expect(
        capturedOptions?.sendTimeout,
        DefaultMealRepository.estimateTimeout,
      );
      expect(dio.options.receiveTimeout, ApiClient.receiveTimeout);
    },
  );
}

class _RecordingAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) _handler;

  _RecordingAdapter(this._handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _handler(options);

  @override
  void close({bool force = false}) {}
}
