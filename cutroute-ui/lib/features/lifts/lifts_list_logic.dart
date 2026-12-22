import '../../core/utils/date_formatting.dart';
import '../../core/utils/pluralize.dart';
import '../workouts/training_progress_logic.dart';
import 'lift_logic.dart';
import 'lift_models.dart';

class LiftListRowSummary {
  final List<LiftListPoint> pointsInRange;
  final String valueLabel;
  final String changeLabel;
  final bool hasSparkline;
  final String semanticLabel;

  const LiftListRowSummary({
    required this.pointsInRange,
    required this.valueLabel,
    required this.changeLabel,
    required this.hasSparkline,
    required this.semanticLabel,
  });
}

String _rangePhrase(TrainingRange range) {
  return switch (range) {
    TrainingRange.fourWeeks => 'these 4 weeks',
    TrainingRange.twelveWeeks => 'these 12 weeks',
    TrainingRange.oneYear => 'the last year',
  };
}

int _calendarDaysBetween(DateTime start, DateTime end) {
  final a = DateTime.utc(start.year, start.month, start.day);
  final b = DateTime.utc(end.year, end.month, end.day);
  return b.difference(a).inDays;
}

String _formatSpan(int days) {
  if (days < 14) {
    return pluralize(days, 'day');
  }
  return pluralize((days / 7).round(), 'week');
}

/// Returns x offsets in calendar days from the first point in [points].
List<double> sparklineDayOffsets(List<LiftListPoint> points) {
  if (points.isEmpty) return const [];
  final first = points.first.localDate;
  return [
    for (final p in points) _calendarDaysBetween(first, p.localDate).toDouble(),
  ];
}

LiftListRowSummary summarizeLiftListItem(
  LiftListItem item,
  TrainingRange range,
  DateTime today,
) {
  final t = stripTime(today);
  final cutoff = stepCalendarDay(t, -(range.days - 1));
  final inRange = [
    for (final p in item.points)
      if (!stripTime(p.localDate).isBefore(cutoff)) p,
  ];

  final latestPoint = inRange.isNotEmpty
      ? inRange.last
      : (item.points.isNotEmpty ? item.points.last : null);
  final String valueLabel;
  if (latestPoint == null) {
    valueLabel = '';
  } else if (item.bodyweight) {
    valueLabel = pluralize(latestPoint.topReps, 'rep');
  } else {
    valueLabel = '${formatWeight(latestPoint.topWeightKg)} kg';
  }

  final String changeLabel;
  final phrase = _rangePhrase(range);
  if (inRange.isEmpty) {
    changeLabel = 'Not done in $phrase';
  } else if (inRange.length == 1) {
    changeLabel = '1 session in $phrase';
  } else {
    final first = inRange.first;
    final last = inRange.last;
    final days = _calendarDaysBetween(first.localDate, last.localDate);
    final spanText = days == 0 ? 'on the same day' : 'in ${_formatSpan(days)}';
    final sameSpanText = days == 0
        ? 'on the same day'
        : 'over ${_formatSpan(days)}';
    if (item.bodyweight) {
      final diff = last.topReps - first.topReps;
      if (diff == 0) {
        changeLabel = 'same reps $sameSpanText';
      } else if (diff > 0) {
        changeLabel = 'up ${pluralize(diff, 'rep')} $spanText';
      } else {
        changeLabel = 'down ${pluralize(-diff, 'rep')} $spanText';
      }
    } else {
      final diff = double.parse(
        (last.topWeightKg - first.topWeightKg).toStringAsFixed(2),
      );
      if (diff == 0) {
        changeLabel = 'same weight $sameSpanText';
      } else if (diff > 0) {
        changeLabel = 'up ${formatWeight(diff)} kg $spanText';
      } else {
        changeLabel = 'down ${formatWeight(-diff)} kg $spanText';
      }
    }
  }

  final semanticParts = [
    item.name,
    if (valueLabel.isNotEmpty) valueLabel,
    changeLabel,
  ];

  return LiftListRowSummary(
    pointsInRange: inRange,
    valueLabel: valueLabel,
    changeLabel: changeLabel,
    hasSparkline: inRange.length >= 2,
    semanticLabel: semanticParts.join(', '),
  );
}
