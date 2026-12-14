import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/features/reviews/review_logic.dart';
import 'package:cutroute/features/reviews/review_models.dart';

Review _makeReview({
  String id = 'r1',
  ReviewType type = ReviewType.dailyWorkout,
  String date = '2026-12-14',
  String text = 'You trained well.',
  DateTime? updatedAt,
}) {
  final stamp = updatedAt ?? DateTime.utc(2026, 12, 14, 12, 0);
  return Review(
    id: id,
    reviewType: type,
    date: date,
    reviewText: text,
    createdAt: stamp,
    updatedAt: stamp,
  );
}

void main() {
  group('reviewTitle', () {
    test('returns plain titles for each ReviewType', () {
      expect(reviewTitle(ReviewType.dailyWorkout), 'Workout review');
      expect(reviewTitle(ReviewType.dailyMeal), 'Meal review');
      expect(reviewTitle(ReviewType.weekly), 'Weekly review');
    });
  });

  group('formatReviewDayLabel', () {
    final today = DateTime(2026, 12, 14);

    test('daily reviews show Today, Yesterday, or full weekday/date', () {
      expect(
        formatReviewDayLabel(_makeReview(date: '2026-12-14'), today),
        'Today',
      );
      expect(
        formatReviewDayLabel(
          _makeReview(type: ReviewType.dailyMeal, date: '2026-12-13'),
          today,
        ),
        'Yesterday',
      );
      expect(
        formatReviewDayLabel(_makeReview(date: '2026-12-11'), today),
        'Friday 11 December',
      );
      expect(
        formatReviewDayLabel(_makeReview(date: '2025-12-11'), today),
        'Thursday 11 December 2025',
      );
    });

    test('weekly review shows 7 days to full day name', () {
      expect(
        formatReviewDayLabel(
          _makeReview(type: ReviewType.weekly, date: '2026-12-14'),
          today,
        ),
        '7 days to Monday 14 December',
      );
      expect(
        formatReviewDayLabel(
          _makeReview(type: ReviewType.weekly, date: '2026-12-11'),
          today,
        ),
        '7 days to Friday 11 December',
      );
      expect(
        formatReviewDayLabel(
          _makeReview(type: ReviewType.weekly, date: '2025-12-11'),
          today,
        ),
        '7 days to Thursday 11 December 2025',
      );
    });
  });

  group('formatWrittenAtLabel', () {
    test('uses phone local calendar day without showing a time', () {
      final today = DateTime(2026, 12, 14);
      final sameDayLocal = DateTime(2026, 12, 14, 9, 45);
      final yesterdayLocal = DateTime(2026, 12, 13, 23, 15);
      final olderLocal = DateTime(2026, 12, 11, 16, 30);

      expect(formatWrittenAtLabel(sameDayLocal, today), 'Written today');
      expect(formatWrittenAtLabel(yesterdayLocal, today), 'Written yesterday');
      expect(
        formatWrittenAtLabel(olderLocal, today),
        'Written Friday 11 December',
      );
    });
  });

  group('parseReviewText', () {
    test('splits summary, What went well items, and Try next items', () {
      const raw =
          'You completed 2 sessions for 65 min total.\n\n'
          'What went well\n'
          '• Bench Press hit 82.5 kg across 2 sets.\n'
          '• You logged an effort rating of 8 out of 10.\n\n'
          'Try next\n'
          '• Keep logging every set next session.';

      final parsed = parseReviewText(raw);
      expect(parsed.summary, 'You completed 2 sessions for 65 min total.');
      expect(parsed.wentWell, [
        'Bench Press hit 82.5 kg across 2 sets.',
        'You logged an effort rating of 8 out of 10.',
      ]);
      expect(parsed.tryNext, ['Keep logging every set next session.']);
    });

    test('handles missing sections and summary-only reviews', () {
      const summaryOnly = 'You logged 1050 kcal across 2 meals.';
      final parsedOnly = parseReviewText(summaryOnly);
      expect(parsedOnly.summary, summaryOnly);
      expect(parsedOnly.wentWell, isEmpty);
      expect(parsedOnly.tryNext, isEmpty);

      const missingWentWell =
          'You logged 300 kcal.\n\n'
          'Try next\n'
          '• Log dinner too.';
      final parsedPartial = parseReviewText(missingWentWell);
      expect(parsedPartial.summary, 'You logged 300 kcal.');
      expect(parsedPartial.wentWell, isEmpty);
      expect(parsedPartial.tryNext, ['Log dinner too.']);
    });
  });

  group('classifyReviewActionError', () {
    test('422 is a non-error notice without Try again', () {
      final result = classifyReviewActionError(
        const ApiException.validation(
          'No workouts logged today. Log one, then come back for a review.',
        ),
      );
      expect(result.isNotice, isTrue);
      expect(result.canRetry, isFalse);
      expect(result.shouldReloadList, isFalse);
      expect(
        result.message,
        'No workouts logged today. Log one, then come back for a review.',
      );
    });

    test('429 keeps server message without Try again', () {
      final result = classifyReviewActionError(
        const ApiException(
          429,
          "You've used today's 10 reviews. You can ask for more tomorrow.",
        ),
      );
      expect(result.isNotice, isFalse);
      expect(result.canRetry, isFalse);
      expect(result.shouldReloadList, isFalse);
      expect(
        result.message,
        "You've used today's 10 reviews. You can ask for more tomorrow.",
      );
    });

    test('503 returns friendly message with Try again', () {
      final result = classifyReviewActionError(
        const ApiException.server('internal details hidden', 503),
      );
      expect(result.isNotice, isFalse);
      expect(result.canRetry, isTrue);
      expect(result.shouldReloadList, isFalse);
      expect(
        result.message,
        "Reviews aren't available right now. Please try again later.",
      );
    });

    test('offline and timeout allow Try again and timeout reloads list', () {
      final offline = classifyReviewActionError(const ApiException.offline());
      expect(offline.isNotice, isFalse);
      expect(offline.canRetry, isTrue);
      expect(offline.shouldReloadList, isFalse);
      expect(offline.message, const ApiException.offline().userMessage);

      final timeout = classifyReviewActionError(const ApiException.timeout());
      expect(timeout.isNotice, isFalse);
      expect(timeout.canRetry, isTrue);
      expect(timeout.shouldReloadList, isTrue);
      expect(timeout.message, const ApiException.timeout().userMessage);
    });
  });

  group('upsertReviewInList', () {
    test('inserts, replaces by id, and sorts newest date then updatedAt', () {
      final older = _makeReview(
        id: 'r-old',
        type: ReviewType.dailyMeal,
        date: '2026-12-12',
        updatedAt: DateTime.utc(2026, 12, 12, 10),
      );
      final todayMeal = _makeReview(
        id: 'r-meal',
        type: ReviewType.dailyMeal,
        date: '2026-12-14',
        updatedAt: DateTime.utc(2026, 12, 14, 9),
      );
      final todayWorkout = _makeReview(
        id: 'r-work',
        type: ReviewType.dailyWorkout,
        date: '2026-12-14',
        updatedAt: DateTime.utc(2026, 12, 14, 11),
      );

      var list = upsertReviewInList([older, todayMeal], todayWorkout);
      expect(list.map((r) => r.id), ['r-work', 'r-meal', 'r-old']);

      final replacedMeal = _makeReview(
        id: 'r-meal',
        type: ReviewType.dailyMeal,
        date: '2026-12-14',
        text: 'Updated meal review',
        updatedAt: DateTime.utc(2026, 12, 14, 15),
      );
      list = upsertReviewInList(list, replacedMeal);
      expect(list.map((r) => r.id), ['r-meal', 'r-work', 'r-old']);
      expect(list.first.reviewText, 'Updated meal review');
    });
  });
}
