import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/utils/consent_store.dart';
import 'package:cutroute/features/reviews/review_models.dart';
import 'package:cutroute/features/reviews/review_providers.dart';
import 'package:cutroute/features/reviews/review_repository.dart';
import 'package:cutroute/screens/ai_reviews_hub_screen.dart';
import 'package:cutroute/screens/review_detail_screen.dart';
import '../test_utils/layout_harness.dart';

class _MockReviewRepository extends Mock implements ReviewRepository {}

void main() {
  final fixedNow = DateTime(2026, 12, 14, 12, 0);

  final longReview = Review(
    id: 'rev-long',
    reviewType: ReviewType.weekly,
    date: '2026-12-14',
    reviewText:
        'You trained 4 days, logged 18 meals across 6 days, walked an average of 9,450 steps, '
        'and kept your weight moving steadily from 81.2 kg to 80.5 kg across the week.\n\n'
        'What went well\n'
        '• You kept protein consistent across your logged days even when dinner calories varied.\n'
        '• Your squat and bench press sets stayed steady at 80 kg across multiple sessions.\n'
        '• You logged cardio on two separate days to keep weekly movement high.\n\n'
        'Try next\n'
        '• Log meals on the one missing day so your weekly averages reflect the full week.\n'
        '• Keep rating how hard workouts feel so recovery estimates stay helpful.\n'
        '• Stay patient with small day-to-day changes on the scale.',
    createdAt: DateTime.utc(2026, 12, 14, 10),
    updatedAt: DateTime.utc(2026, 12, 14, 10),
  );

  group('AiReviewsHubScreen layout at 360x640', () {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('list, notice, and three rows hold at ${scale}x text', (
        tester,
      ) async {
        final repo = _MockReviewRepository();
        when(() => repo.quota()).thenAnswer(
          (_) async => const ReviewQuota(dailyLimit: 10, remaining: 7),
        );
        when(() => repo.list(days: 30)).thenAnswer(
          (_) async => [
            longReview,
            Review(
              id: 'rev-day',
              reviewType: ReviewType.dailyWorkout,
              date: '2026-12-13',
              reviewText:
                  'You completed 2 sessions for 65 min total and lifted 2,200 kg.',
              createdAt: DateTime.utc(2026, 12, 13, 18),
              updatedAt: DateTime.utc(2026, 12, 13, 18),
            ),
          ],
        );
        when(
          () => repo.create(
            type: ReviewType.dailyWorkout,
            date: '2026-12-14',
            redo: false,
          ),
        ).thenThrow(
          const ApiException.validation(
            'No workouts logged today. Log one, then come back for a review.',
          ),
        );

        await pumpAtScale(
          tester,
          const AiReviewsHubScreen(),
          textScale: scale,
          overrides: [
            reviewRepositoryProvider.overrideWithValue(repo),
            reviewsClockProvider.overrideWithValue(() => fixedNow),
            reviewConsentStoreProvider.overrideWithValue(
              InMemoryConsentStore(accepted: true),
            ),
          ],
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expectMinTapTarget(
          tester,
          find.widgetWithText(InkWell, "Review today's workout"),
          56,
        );
        expectMinTapTarget(
          tester,
          find.widgetWithText(InkWell, "Review today's meals"),
          56,
        );
        expectMinTapTarget(
          tester,
          find.widgetWithText(InkWell, 'Review this week'),
          56,
        );

        await tester.tap(find.text("Review today's workout"));
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
      });

      testWidgets('empty state holds at ${scale}x text', (tester) async {
        final repo = _MockReviewRepository();
        when(() => repo.quota()).thenAnswer(
          (_) async => const ReviewQuota(dailyLimit: 10, remaining: 7),
        );
        when(() => repo.list(days: 30)).thenAnswer((_) async => []);

        await pumpAtScale(
          tester,
          const AiReviewsHubScreen(),
          textScale: scale,
          overrides: [
            reviewRepositoryProvider.overrideWithValue(repo),
            reviewsClockProvider.overrideWithValue(() => fixedNow),
            reviewConsentStoreProvider.overrideWithValue(
              InMemoryConsentStore(accepted: true),
            ),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
      });

      testWidgets('Google consent notice holds at ${scale}x text', (
        tester,
      ) async {
        final repo = _MockReviewRepository();
        when(() => repo.quota()).thenAnswer(
          (_) async => const ReviewQuota(dailyLimit: 10, remaining: 7),
        );
        when(() => repo.list(days: 30)).thenAnswer((_) async => []);

        await pumpAtScale(
          tester,
          const AiReviewsHubScreen(),
          textScale: scale,
          overrides: [
            reviewRepositoryProvider.overrideWithValue(repo),
            reviewsClockProvider.overrideWithValue(() => fixedNow),
            reviewConsentStoreProvider.overrideWithValue(
              InMemoryConsentStore(accepted: false),
            ),
          ],
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text("Review today's workout"));
        await tester.pumpAndSettle();
        expect(find.text('Your log is sent to Google'), findsOneWidget);
        expectNoOverflow(tester);
        expectMinTapTarget(tester, find.widgetWithText(TextButton, 'Not now'));
        expectMinTapTarget(
          tester,
          find.widgetWithText(ElevatedButton, 'Continue'),
        );
      });
    }
  });

  group('ReviewDetailScreen layout at 360x640', () {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('long review holds at ${scale}x text', (tester) async {
        final repo = _MockReviewRepository();
        when(() => repo.quota()).thenAnswer(
          (_) async => const ReviewQuota(dailyLimit: 10, remaining: 7),
        );
        when(() => repo.list(days: 30)).thenAnswer((_) async => [longReview]);

        await pumpAtScale(
          tester,
          ReviewDetailScreen(review: longReview),
          textScale: scale,
          overrides: [
            reviewRepositoryProvider.overrideWithValue(repo),
            reviewsClockProvider.overrideWithValue(() => fixedNow),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        await tester.ensureVisible(find.text('Redo'));
        await tester.pumpAndSettle();
        expectMinTapTarget(tester, find.widgetWithText(InkWell, 'Redo'));
      });
    }
  });
}
