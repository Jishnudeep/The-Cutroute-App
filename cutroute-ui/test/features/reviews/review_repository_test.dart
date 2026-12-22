import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/features/reviews/review_models.dart';
import 'package:cutroute/features/reviews/review_repository.dart';

class _MockApiClient extends Mock implements ApiClient {}

void main() {
  late _MockApiClient client;
  late DefaultReviewRepository repo;

  setUp(() {
    client = _MockApiClient();
    repo = DefaultReviewRepository(client: client);
  });

  test('list(days: 30) calls GET /api/reviews and parses items', () async {
    when(() => client.getJson('/api/reviews', query: {'days': 30})).thenAnswer(
      (_) async => {
        'data': [
          {
            'id': 'rev-1',
            'review_type': 'daily_workout',
            'date': '2026-12-14',
            'review_text': 'Good work.',
            'created_at': '2026-12-14T10:00:00+00:00',
            'updated_at': '2026-12-14T10:00:00+00:00',
          },
        ],
      },
    );

    final reviews = await repo.list();
    expect(reviews, hasLength(1));
    expect(reviews.first.id, 'rev-1');
    expect(reviews.first.reviewType, ReviewType.dailyWorkout);
    expect(reviews.first.date, '2026-12-14');
    expect(reviews.first.reviewText, 'Good work.');
  });

  test('quota() calls GET /api/reviews/quota and parses limits', () async {
    when(
      () => client.getJson('/api/reviews/quota'),
    ).thenAnswer((_) async => {'daily_limit': 10, 'remaining': 7});

    final quota = await repo.quota();
    expect(quota.dailyLimit, 10);
    expect(quota.remaining, 7);
  });

  test(
    'create sends review_type, date, redo and uses a 25 second timeout',
    () async {
      when(
        () => client.postJson(
          '/api/reviews',
          {'review_type': 'weekly', 'date': '2026-12-14', 'redo': true},
          cancelToken: any(named: 'cancelToken'),
          timeout: const Duration(seconds: 25),
        ),
      ).thenAnswer(
        (_) async => {
          'id': 'rev-w',
          'review_type': 'weekly',
          'date': '2026-12-14',
          'review_text': 'Steady week.',
          'created_at': '2026-12-14T10:00:00+00:00',
          'updated_at': '2026-12-14T11:00:00+00:00',
        },
      );

      final created = await repo.create(
        type: ReviewType.weekly,
        date: '2026-12-14',
        redo: true,
      );
      expect(created.id, 'rev-w');
      expect(created.reviewType, ReviewType.weekly);
      expect(created.reviewText, 'Steady week.');

      verify(
        () => client.postJson(
          '/api/reviews',
          {'review_type': 'weekly', 'date': '2026-12-14', 'redo': true},
          cancelToken: any(named: 'cancelToken'),
          timeout: const Duration(seconds: 25),
        ),
      ).called(1);
    },
  );
}
