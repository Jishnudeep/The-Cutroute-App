import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/features/cardio/cardio_models.dart';
import 'package:cutroute/features/cardio/cardio_repository.dart';
import 'package:cutroute/features/cardio/cardio_validation.dart';
import '../../test_utils/fake_backend.dart';

void main() {
  group('cardio validation', () {
    test('minutes allows whole numbers 1..600 only', () {
      expect(validateCardioMinutes(''), isNotNull);
      expect(validateCardioMinutes('0'), isNotNull);
      expect(validateCardioMinutes('601'), isNotNull);
      expect(validateCardioMinutes('30.5'), isNotNull);
      expect(validateCardioMinutes('1'), isNull);
      expect(validateCardioMinutes('600'), isNull);
    });

    test(
      'distance is optional, accepts comma or dot, 0..500, at most 2 decimals',
      () {
        expect(validateCardioDistanceKm(''), isNull);
        expect(validateCardioDistanceKm('  '), isNull);
        expect(validateCardioDistanceKm('0'), isNull);
        expect(validateCardioDistanceKm('5.25'), isNull);
        expect(validateCardioDistanceKm('5,25'), isNull);
        expect(validateCardioDistanceKm('500'), isNull);
        expect(validateCardioDistanceKm('500.00'), isNull);
        expect(validateCardioDistanceKm('-0.1'), isNotNull);
        expect(validateCardioDistanceKm('500.01'), isNotNull);
        expect(validateCardioDistanceKm('5.123'), isNotNull);
        expect(validateCardioDistanceKm('5,123'), isNotNull);
        expect(validateCardioDistanceKm('1e2'), isNotNull);
        expect(validateCardioDistanceKm('abc'), isNotNull);
      },
    );

    test('calories is optional, whole number 0..5000', () {
      expect(validateCardioCalories(''), isNull);
      expect(validateCardioCalories('0'), isNull);
      expect(validateCardioCalories('5000'), isNull);
      expect(validateCardioCalories('-1'), isNotNull);
      expect(validateCardioCalories('5001'), isNotNull);
      expect(validateCardioCalories('420.5'), isNotNull);
    });

    test('steps requires whole number 0..100000', () {
      expect(validateSteps(''), isNotNull);
      expect(validateSteps('-1'), isNotNull);
      expect(validateSteps('100001'), isNotNull);
      expect(validateSteps('8420.5'), isNotNull);
      expect(validateSteps('0'), isNull);
      expect(validateSteps('100000'), isNull);
    });
  });

  group('DefaultCardioRepository', () {
    late FakeBackend backend;
    late ApiClient client;
    late DefaultCardioRepository repo;

    setUp(() {
      backend = FakeBackend([
        FakeUser(email: 'a@example.com', accessToken: 'tok-a'),
      ]);
      final dio = Dio(BaseOptions(baseUrl: 'http://test'))
        ..httpClientAdapter = backend;
      client = ApiClient(
        dio: dio,
        store: InMemoryTokenStore(
          const Tokens(access: 'tok-a', refresh: 'ref-a'),
        ),
        refresh: (_) async => const Tokens(access: 'tok-a', refresh: 'ref-a'),
        onSignedOut: () {},
        timezone: 'UTC',
      );
      repo = DefaultCardioRepository(client: client);
    });

    test(
      'listSessions and listSteps request 31 and 8 days by default',
      () async {
        await repo.listSessions();
        await repo.listSteps();
        expect(backend.cardioSessionsDaysQueries, [31]);
        expect(backend.cardioStepsDaysQueries, [8]);
      },
    );

    test(
      'createSession rounds distance to 2 decimals, sends null for omitted optionals, and omits type',
      () async {
        const draft = CardioSessionDraft(
          id: '11111111-1111-4111-8111-111111111111',
          activityType: CardioType.running,
          intensity: CardioIntensity.moderate,
          durationMinutes: 30,
          distanceKm: 5.123,
          caloriesBurned: null,
          date: '2026-12-14',
        );

        final created = await repo.createSession(draft);
        expect(created.distanceKm, 5.12);
        expect(created.caloriesBurned, isNull);
        expect(backend.cardioCreateBodies, hasLength(1));
        expect(backend.cardioCreateBodies.first.containsKey('type'), isFalse);
        expect(backend.cardioCreateBodies.first['distance_km'], 5.12);
        expect(backend.cardioCreateBodies.first['calories_burned'], isNull);
        expect(backend.cardioDeletedIds, isEmpty);
      },
    );

    test(
      'reconciles mismatched idempotent response by deleting and recreating with a new id',
      () async {
        final user = backend.usersByEmail['a@example.com']!;
        user.cardioSessions.add({
          'id': '11111111-1111-4111-8111-111111111111',
          'user_id': 'a@example.com',
          'activity_type': 'walking',
          'intensity': 'low',
          'duration_minutes': 15,
          'calories_burned': null,
          'distance_km': null,
          'date': '2026-12-14',
          'created_at': '2026-12-14T08:00:00Z',
          'updated_at': '2026-12-14T08:00:00Z',
        });

        const draft = CardioSessionDraft(
          id: '11111111-1111-4111-8111-111111111111',
          activityType: CardioType.cycling,
          intensity: CardioIntensity.high,
          durationMinutes: 45,
          caloriesBurned: 420,
          distanceKm: 18.5,
          date: '2026-12-14',
        );
        String? rotatedTo;
        final created = await repo.createSession(
          draft,
          onIdRotated: (newId) => rotatedTo = newId,
        );

        expect(backend.cardioDeletedIds, [
          '11111111-1111-4111-8111-111111111111',
        ]);
        expect(rotatedTo, isNotNull);
        expect(rotatedTo, isNot('11111111-1111-4111-8111-111111111111'));
        expect(created.id, rotatedTo);
        expect(created.activityType, CardioType.cycling);
        expect(created.durationMinutes, 45);
        expect(user.cardioSessions, hasLength(1));
        expect(user.cardioSessions.single['id'], rotatedTo);
      },
    );

    test(
      'rethrows when delete fails during lost-response reconciliation',
      () async {
        final user = backend.usersByEmail['a@example.com']!;
        user.cardioSessions.add({
          'id': '11111111-1111-4111-8111-111111111111',
          'user_id': 'a@example.com',
          'activity_type': 'walking',
          'intensity': 'low',
          'duration_minutes': 15,
          'calories_burned': null,
          'distance_km': null,
          'date': '2026-12-14',
          'created_at': '2026-12-14T08:00:00Z',
          'updated_at': '2026-12-14T08:00:00Z',
        });
        backend.failCardioDelete = true;

        const draft = CardioSessionDraft(
          id: '11111111-1111-4111-8111-111111111111',
          activityType: CardioType.cycling,
          intensity: CardioIntensity.high,
          durationMinutes: 45,
          date: '2026-12-14',
        );
        await expectLater(
          () => repo.createSession(draft),
          throwsA(isA<ApiException>()),
        );
        expect(backend.cardioCreateBodies, hasLength(1));
      },
    );

    test('deleteSession throws 404 when already deleted', () async {
      await expectLater(
        () => repo.deleteSession('missing-id'),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 404),
        ),
      );
    });

    test('saveSteps posts step_count and date', () async {
      final saved = await repo.saveSteps(stepCount: 8420, date: '2026-12-14');
      expect(saved.stepCount, 8420);
      expect(saved.date, '2026-12-14');
      expect(backend.stepsSaveBodies, [
        {'step_count': 8420, 'date': '2026-12-14'},
      ]);
    });
  });
}
