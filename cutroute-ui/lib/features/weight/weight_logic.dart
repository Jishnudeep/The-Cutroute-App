import '../../core/utils/date_formatting.dart';
import '../../core/utils/pluralize.dart';
import '../profile/profile_models.dart';
import 'weight_models.dart';

const _shortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

const _shortWeekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

enum WeightRange {
  days30(30, '30 days'),
  days90(90, '90 days'),
  all(null, 'All');

  final int? days;
  final String label;

  const WeightRange(this.days, this.label);
}

/// Rounds to exactly 1 decimal place so requests never carry float dust like
/// `82.60000000001`.
double roundWeightKg(double value) => double.parse(value.toStringAsFixed(1));

String formatWeightKg(double value) =>
    '${roundWeightKg(value).toStringAsFixed(1)} kg';

/// Drops trailing `.0` for target weights (e.g. `78`, `78.5`).
String formatTargetWeight(double value) {
  final rounded = roundWeightKg(value);
  if (rounded == rounded.roundToDouble()) {
    return rounded.round().toString();
  }
  return rounded.toStringAsFixed(1);
}

String formatHeroTrendSubtitle(double? weeklyRateKg) {
  if (weeklyRateKg == null) return 'trend weight';
  if (weeklyRateKg.abs() < 0.05) return 'trend weight, holding steady';
  final mag = weeklyRateKg.abs().toStringAsFixed(1);
  if (weeklyRateKg < 0) return 'trend weight, down $mag kg a week';
  return 'trend weight, up $mag kg a week';
}

String formatWeighInRelativeDay(DateTime date, DateTime today) {
  final d = stripTime(date);
  final t = stripTime(today);
  if (d == t) return 'today';
  if (d == stepCalendarDay(t, -1)) return 'yesterday';
  final base = 'on ${d.day} ${_shortMonths[d.month - 1]}';
  return d.year == t.year ? base : '$base ${d.year}';
}

String formatWeighInRowDate(DateTime date, DateTime today) {
  final d = stripTime(date);
  final t = stripTime(today);
  final base =
      '${_shortWeekdays[d.weekday - 1]} ${d.day} ${_shortMonths[d.month - 1]}';
  return d.year == t.year ? base : '$base ${d.year}';
}

String formatSheetTodaySubtitle(DateTime today) {
  final d = stripTime(today);
  return 'Today, ${d.day} ${_shortMonths[d.month - 1]}';
}

String formatSheetDaySubtitle(DateTime targetDay, DateTime today) {
  final d = stripTime(targetDay);
  final t = stripTime(today);
  if (d == t) return formatSheetTodaySubtitle(t);
  if (d == stepCalendarDay(t, -1)) {
    return 'Yesterday, ${d.day} ${_shortMonths[d.month - 1]}';
  }
  return formatWeighInRowDate(d, t);
}

/// Prefills [targetDay]'s weight when it already has one, otherwise the most
/// recent weigh-in before [targetDay]. Falls back to [latest]/[trend]/[profile]
/// when logging today without history.
double? resolveWeightSheetPrefill({
  required DateTime targetDay,
  required List<WeightLogEntry> history,
  required WeightTrend? trend,
  required WeightLogEntry? latest,
  required Profile? profile,
}) {
  final target = stripTime(targetDay);

  WeightLogEntry? exact;
  WeightLogEntry? prior;
  for (final entry in history) {
    final entryDay = stripTime(entry.date);
    if (entryDay == target) {
      exact = entry;
      break;
    }
    if (entryDay.isBefore(target) &&
        (prior == null || entryDay.isAfter(stripTime(prior.date)))) {
      prior = entry;
    }
  }
  if (exact != null) return exact.weightKg;
  if (prior != null) return prior.weightKg;

  if (trend != null) {
    WeightTrendPoint? exactPt;
    WeightTrendPoint? priorPt;
    for (final p in trend.points) {
      final pDay = stripTime(p.date);
      if (pDay == target) {
        exactPt = p;
        break;
      }
      if (pDay.isBefore(target) &&
          (priorPt == null || pDay.isAfter(stripTime(priorPt.date)))) {
        priorPt = p;
      }
    }
    if (exactPt != null) return exactPt.weightKg;
    if (priorPt != null) return priorPt.weightKg;
  }

  // Fallback for today (or when no prior entry exists in history/trend).
  if (latest != null && !stripTime(latest.date).isAfter(target)) {
    return latest.weightKg;
  }
  return profile?.weightKg;
}

/// Only updates `profile.weight_kg` when no newer weigh-in exists than
/// [savedDay]. When fetching the latest weigh-in fails ([latestFetchFailed]),
/// update for today and keep the current profile weight for a past day.
bool shouldUpdateProfileWeight({
  required DateTime savedDay,
  required DateTime today,
  required WeightLogEntry? latest,
  bool latestFetchFailed = false,
}) {
  final target = stripTime(savedDay);
  if (latestFetchFailed) {
    return target == stripTime(today);
  }
  if (latest != null && stripTime(latest.date).isAfter(target)) {
    return false;
  }
  return true;
}

String? formatReplaceDayMessage({
  required DateTime targetDay,
  required DateTime today,
  required WeightLogEntry? existingForDay,
  double? fallbackDayWeightKg,
}) {
  final d = stripTime(targetDay);
  final t = stripTime(today);
  if (d == t) {
    return formatReplaceTodayMessage(
      latest: existingForDay,
      today: t,
      fallbackTodayWeightKg: fallbackDayWeightKg,
    );
  }
  final weightKg = existingForDay?.weightKg ?? fallbackDayWeightKg;
  if (weightKg == null) return null;
  final weight = formatWeightKg(weightKg);
  if (d == stepCalendarDay(t, -1)) {
    return "Replaces yesterday's $weight";
  }
  return "Replaces ${d.day} ${_shortMonths[d.month - 1]}'s $weight";
}

String formatMonthYear(DateTime date) =>
    '${_shortMonths[date.month - 1]} ${date.year}';

/// Formats signed weight changes using U+2212 (`−`), `+`, and unsigned `0.0 kg`.
String formatSignedWeightChange(double value) {
  final rounded = roundWeightKg(value);
  if (rounded == 0.0) return '0.0 kg';
  if (rounded < 0) return '\u2212${rounded.abs().toStringAsFixed(1)} kg';
  return '+${rounded.toStringAsFixed(1)} kg';
}

String formatWeeklyRateValue(double weeklyRateKg) {
  final rounded = roundWeightKg(weeklyRateKg);
  if (rounded == 0.0) return '0.0 kg a week';
  return '${formatSignedWeightChange(rounded)} a week';
}

String formatPaceStatus(WeightPaceStatus status) {
  return switch (status) {
    WeightPaceStatus.onPace => 'On pace',
    WeightPaceStatus.ahead => 'Ahead of plan',
    WeightPaceStatus.behind => 'Behind plan',
  };
}

String formatPlannedRateSubtitle(double plannedWeeklyRateKg) {
  if (plannedWeeklyRateKg.abs() < 0.05) return 'Plan: holding steady';
  final mag = plannedWeeklyRateKg.abs().toStringAsFixed(1);
  if (plannedWeeklyRateKg < 0) return 'Plan: down $mag kg a week';
  return 'Plan: up $mag kg a week';
}

int _calendarDaysAgo(DateTime earlier, DateTime later) {
  final a = DateTime.utc(earlier.year, earlier.month, earlier.day);
  final b = DateTime.utc(later.year, later.month, later.day);
  return b.difference(a).inDays;
}

String? formatProjectionReason(WeightTrend trend, DateTime today) {
  final projection = trend.projection;
  final reason = projection.reason;
  if (reason == null || projection.date != null) return null;

  return switch (reason) {
    WeightProjectionReason.needWeighIns =>
      '${pluralize(projection.weighInsNeeded, 'more weigh-in')} to project a date',
    WeightProjectionReason.needDays =>
      '${pluralize(projection.daysNeeded, 'more day')} of weigh-ins to project a date',
    WeightProjectionReason.notHeading =>
      "No date while the trend isn't moving toward your target",
    WeightProjectionReason.tooFar =>
      'At this pace your target is more than 2 years away',
    WeightProjectionReason.noTarget => 'Add a target weight to see a date',
    WeightProjectionReason.stale => _formatStaleMessage(
      trend.latestDate,
      today,
    ),
    WeightProjectionReason.reached => null,
  };
}

String _formatStaleMessage(DateTime? latestDate, DateTime today) {
  if (latestDate == null) {
    return 'Weigh in to update your trend';
  }
  final days = _calendarDaysAgo(latestDate, today);
  final String ago;
  if (days >= 14) {
    ago = '${pluralize(days ~/ 7, 'week')} ago';
  } else if (days > 0) {
    ago = '${pluralize(days, 'day')} ago';
  } else {
    ago = 'a while ago';
  }
  return 'Your last weigh-in was $ago. Weigh in to update your trend';
}

List<WeightTrendPoint> filterWeightPoints(
  List<WeightTrendPoint> points,
  WeightRange range,
  DateTime today,
) {
  final days = range.days;
  if (days == null) return List<WeightTrendPoint>.from(points);
  // N-day window is today and the (N - 1) calendar days before it.
  final cutoff = stepCalendarDay(stripTime(today), -(days - 1));
  return [
    for (final p in points)
      if (!stripTime(p.date).isBefore(cutoff)) p,
  ];
}

/// Target is shown on the chart only when it lies within 8 kg of the plotted
/// weigh-in and trend values.
bool isTargetVisibleOnChart(
  List<WeightTrendPoint> points,
  double? targetWeightKg,
) {
  if (targetWeightKg == null || points.isEmpty) return false;
  var minVal = points.first.weightKg;
  var maxVal = points.first.weightKg;
  for (final p in points) {
    if (p.weightKg < minVal) minVal = p.weightKg;
    if (p.trendKg < minVal) minVal = p.trendKg;
    if (p.weightKg > maxVal) maxVal = p.weightKg;
    if (p.trendKg > maxVal) maxVal = p.trendKg;
  }
  return targetWeightKg >= minVal - 8.0 && targetWeightKg <= maxVal + 8.0;
}

String? formatReplaceTodayMessage({
  required WeightLogEntry? latest,
  required DateTime today,
  double? fallbackTodayWeightKg,
}) {
  final t = stripTime(today);
  if (latest != null && stripTime(latest.date) == t) {
    final isMorning = latest.createdAt.toLocal().hour < 12;
    final weight = formatWeightKg(latest.weightKg);
    return isMorning
        ? "Replaces this morning's $weight"
        : "Replaces today's $weight";
  }
  if (fallbackTodayWeightKg != null) {
    return "Replaces today's ${formatWeightKg(fallbackTodayWeightKg)}";
  }
  return null;
}

String buildWeightChartSemanticLabel({
  required WeightRange range,
  required List<WeightTrendPoint> points,
  required double? weeklyRateKg,
  required double? targetWeightKg,
}) {
  final parts = <String>[
    'Weight trend, ${range.label}',
    pluralize(points.length, 'weigh-in'),
  ];
  if (points.isNotEmpty) {
    parts.add(
      'from ${formatWeightKg(points.first.trendKg)} to ${formatWeightKg(points.last.trendKg)}',
    );
  }
  if (weeklyRateKg != null) {
    if (weeklyRateKg.abs() < 0.05) {
      parts.add('holding steady');
    } else {
      final dir = weeklyRateKg < 0 ? 'down' : 'up';
      parts.add('$dir ${weeklyRateKg.abs().toStringAsFixed(1)} kg a week');
    }
  }
  if (targetWeightKg != null) {
    parts.add('target ${formatTargetWeight(targetWeightKg)} kg');
  }
  return '${parts.join(', ')}.';
}
