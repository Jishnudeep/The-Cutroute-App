import '../../core/api/api_exception.dart';
import '../../core/utils/date_formatting.dart';
import 'review_models.dart';

String reviewTitle(ReviewType type) {
  switch (type) {
    case ReviewType.dailyWorkout:
      return 'Workout review';
    case ReviewType.dailyMeal:
      return 'Meal review';
    case ReviewType.weekly:
      return 'Weekly review';
  }
}

String formatReviewDayLabel(Review review, DateTime today) {
  final day = parseWireDate(review.date);
  final cleanToday = stripTime(today);
  if (review.reviewType == ReviewType.weekly) {
    final base = formatFullDayName(day);
    final suffix = day.year != cleanToday.year ? ' ${day.year}' : '';
    return '7 days to $base$suffix';
  }
  return formatDayLabel(day, cleanToday);
}

String formatWrittenAtLabel(DateTime updatedAt, DateTime today) {
  final writtenDay = stripTime(updatedAt.toLocal());
  final cleanToday = stripTime(today);
  if (writtenDay == cleanToday) return 'Written today';
  if (writtenDay == stepCalendarDay(cleanToday, -1)) {
    return 'Written yesterday';
  }
  final base = formatFullDayName(writtenDay);
  final suffix = writtenDay.year != cleanToday.year
      ? ' ${writtenDay.year}'
      : '';
  return 'Written $base$suffix';
}

class ParsedReviewText {
  final String summary;
  final List<String> wentWell;
  final List<String> tryNext;

  const ParsedReviewText({
    required this.summary,
    required this.wentWell,
    required this.tryNext,
  });
}

List<String> _extractBullets(List<String> lines) {
  final items = <String>[];
  for (final line in lines) {
    var trimmed = line.trim();
    if (trimmed.isEmpty) continue;
    if (trimmed.startsWith('• ')) {
      trimmed = trimmed.substring(2).trim();
    } else if (trimmed.startsWith('- ')) {
      trimmed = trimmed.substring(2).trim();
    }
    if (trimmed.isNotEmpty) {
      items.add(trimmed);
    }
  }
  return items;
}

ParsedReviewText parseReviewText(String reviewText) {
  final normalized = reviewText.replaceAll('\r\n', '\n').trim();
  if (normalized.isEmpty) {
    return const ParsedReviewText(summary: '', wentWell: [], tryNext: []);
  }
  final blocks = normalized
      .split(RegExp(r'\n\s*\n'))
      .map((b) => b.trim())
      .where((b) => b.isNotEmpty)
      .toList();

  final summaryParts = <String>[];
  var wentWell = const <String>[];
  var tryNext = const <String>[];

  for (final block in blocks) {
    final lines = block.split('\n');
    final first = lines.first.trim();
    if (first == 'What went well') {
      wentWell = _extractBullets(lines.skip(1).toList());
    } else if (first == 'Try next') {
      tryNext = _extractBullets(lines.skip(1).toList());
    } else {
      summaryParts.add(block);
    }
  }

  return ParsedReviewText(
    summary: summaryParts.join('\n\n'),
    wentWell: wentWell,
    tryNext: tryNext,
  );
}

String reviewPreviewText(Review review) {
  final parsed = parseReviewText(review.reviewText);
  if (parsed.summary.isNotEmpty) {
    return parsed.summary.replaceAll('\n', ' ');
  }
  return review.reviewText.replaceAll('\n', ' ').trim();
}

class ReviewActionFailure {
  final String message;
  final bool isNotice;
  final bool canRetry;
  final bool shouldReloadList;

  const ReviewActionFailure({
    required this.message,
    required this.isNotice,
    required this.canRetry,
    required this.shouldReloadList,
  });
}

ReviewActionFailure classifyReviewActionError(Object error) {
  if (error is ApiException) {
    if (error.statusCode == 422) {
      return ReviewActionFailure(
        message: error.userMessage,
        isNotice: true,
        canRetry: false,
        shouldReloadList: false,
      );
    }
    if (error.statusCode == 429) {
      return ReviewActionFailure(
        message: error.userMessage,
        isNotice: false,
        canRetry: false,
        shouldReloadList: false,
      );
    }
    if (error.statusCode == 503) {
      return const ReviewActionFailure(
        message: "Reviews aren't available right now. Please try again later.",
        isNotice: false,
        canRetry: true,
        shouldReloadList: false,
      );
    }
    if (error.kind == ApiErrorKind.timeout) {
      return ReviewActionFailure(
        message: error.userMessage,
        isNotice: false,
        canRetry: true,
        shouldReloadList: true,
      );
    }
    return ReviewActionFailure(
      message: error.userMessage,
      isNotice: false,
      canRetry: true,
      shouldReloadList: false,
    );
  }
  return const ReviewActionFailure(
    message: 'Something went wrong. Please try again.',
    isNotice: false,
    canRetry: true,
    shouldReloadList: false,
  );
}

String formatReviewQuotaLine(ReviewQuota quota) {
  if (quota.remaining <= 0) {
    return 'No reviews left today. You can ask for more tomorrow.';
  }
  return '${quota.remaining} of ${quota.dailyLimit} left today';
}

List<Review> upsertReviewInList(List<Review> existing, Review review) {
  final next = [
    review,
    for (final item in existing)
      if (item.id != review.id) item,
  ];
  next.sort((a, b) {
    final dateCmp = b.date.compareTo(a.date);
    if (dateCmp != 0) return dateCmp;
    return b.updatedAt.compareTo(a.updatedAt);
  });
  return next;
}
