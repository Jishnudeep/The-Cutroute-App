import '../../core/models/muscle_group.dart';
import '../../core/utils/date_formatting.dart';
import '../../core/utils/pluralize.dart';
import '../../core/widgets/metric_charts.dart';
import '../cardio/cardio_models.dart';
import 'workout_models.dart';

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

enum TrainingRange {
  fourWeeks(4, '4 weeks', 28),
  twelveWeeks(12, '12 weeks', 84),
  oneYear(52, '1 year', 365);

  final int weeks;
  final String label;
  final int days;

  const TrainingRange(this.weeks, this.label, this.days);
}

enum WeeklyTotalMode {
  volume('Volume'),
  sets('Sets'),
  time('Time');

  final String label;
  const WeeklyTotalMode(this.label);
}

enum StepsCardioMode {
  steps('Steps'),
  cardio('Cardio');

  final String label;
  const StepsCardioMode(this.label);
}

/// Returns the Monday of the week containing [day] (weeks run Monday–Sunday).
DateTime weekStartMonday(DateTime day) {
  final d = stripTime(day);
  return stepCalendarDay(d, -(d.weekday - DateTime.monday));
}

/// Inclusive day count from the Monday 51 weeks before this week's Monday
/// through [today], covering 52 whole Monday–Sunday weeks (<= 364 days).
int trainingHistoryQueryDays(DateTime today) {
  final d = stripTime(today);
  return 51 * 7 + d.weekday;
}

String formatYearMonth(DateTime date) {
  final m = date.month.toString().padLeft(2, '0');
  return '${date.year}-$m';
}

List<WorkoutWeekStats> sliceTrainingWeeks(
  List<WorkoutWeekStats> allWeeks,
  TrainingRange range,
) {
  if (allWeeks.length <= range.weeks) {
    return List<WorkoutWeekStats>.from(allWeeks);
  }
  return allWeeks.sublist(allWeeks.length - range.weeks);
}

WorkoutWeekStats? lastFullWeek(List<WorkoutWeekStats> allWeeks) =>
    allWeeks.length >= 2 ? allWeeks[allWeeks.length - 2] : null;

WorkoutWeekStats? weekBeforeLastFull(List<WorkoutWeekStats> allWeeks) =>
    allWeeks.length >= 3 ? allWeeks[allWeeks.length - 3] : null;

String formatVolumeComparisonSubtitle({
  required WorkoutWeekStats lastFull,
  required WorkoutWeekStats? weekBefore,
}) {
  if (weekBefore == null ||
      weekBefore.sessions <= 0 ||
      weekBefore.volumeKg <= 0) {
    return 'lifted last week';
  }
  final pct =
      ((lastFull.volumeKg - weekBefore.volumeKg) / weekBefore.volumeKg * 100)
          .round();
  if (pct == 0) return 'lifted last week, the same as the week before';
  if (pct > 0) return 'lifted last week, up $pct% on the week before';
  return 'lifted last week, down ${-pct}% on the week before';
}

String formatDurationHoursMinutes(int minutes) {
  if (minutes <= 0) return '0 min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m min';
  if (m == 0) return '$h h';
  return '$h h $m min';
}

String formatCompactNumber(double value) {
  final rounded = value.round();
  if (rounded.abs() < 1000) return formatCommaInt(rounded);
  final k = value / 1000.0;
  final oneDec = (k * 10).round() / 10;
  if (oneDec == oneDec.roundToDouble()) {
    return '${oneDec.round()}K';
  }
  return '${oneDec.toStringAsFixed(1)}K';
}

String formatDecimalOrInt(double value) {
  final oneDec = (value * 10).round() / 10;
  if (oneDec == oneDec.roundToDouble()) {
    return oneDec.round().toString();
  }
  return oneDec.toStringAsFixed(1);
}

double weeklyModeValue(WorkoutWeekStats week, WeeklyTotalMode mode) {
  return switch (mode) {
    WeeklyTotalMode.volume => week.volumeKg,
    WeeklyTotalMode.sets => week.sets.toDouble(),
    WeeklyTotalMode.time => week.minutes.toDouble(),
  };
}

/// Converts a raw weekly value (minutes for Time) into chart plot units
/// (hours for Time; unchanged for volume and sets).
double toWeeklyPlotValue(double value, WeeklyTotalMode mode) =>
    mode == WeeklyTotalMode.time ? value / 60.0 : value;

/// Average across full weeks in [slicedWeeks], excluding the current week
/// (last entry) and every week before the week of [firstWorkoutDate]. Weeks
/// without training after the first workout are real zeros and stay included.
double? computeWeeklyAverage({
  required List<WorkoutWeekStats> slicedWeeks,
  required WeeklyTotalMode mode,
  required DateTime? firstWorkoutDate,
}) {
  if (firstWorkoutDate == null || slicedWeeks.length < 2) return null;
  final firstMonday = weekStartMonday(firstWorkoutDate);
  final fullWeeks = slicedWeeks.sublist(0, slicedWeeks.length - 1);
  final eligible = [
    for (final w in fullWeeks)
      if (!stripTime(w.weekStart).isBefore(firstMonday)) w,
  ];
  if (eligible.isEmpty) return null;
  final sum = eligible.fold<double>(
    0.0,
    (acc, w) => acc + weeklyModeValue(w, mode),
  );
  return sum / eligible.length;
}

String formatWeeklyTotalValue(double value, WeeklyTotalMode mode) {
  return switch (mode) {
    WeeklyTotalMode.volume => formatCompactNumber(value),
    WeeklyTotalMode.sets => formatCommaInt(value.round()),
    WeeklyTotalMode.time => formatDurationHoursMinutes(value.round()),
  };
}

String _formatHoursAxis(double hours) {
  if (hours.abs() < 0.001) return '0';
  final roundedInt = hours.roundToDouble();
  if ((hours - roundedInt).abs() < 0.01) {
    return '${roundedInt.round()} h';
  }
  final roundedOne = (hours * 10).roundToDouble() / 10;
  if ((hours - roundedOne).abs() < 0.01) {
    return '${roundedOne.toStringAsFixed(1)} h';
  }
  return '${hours.toStringAsFixed(2)} h';
}

String formatWeeklyTotalAxisValue(double value, WeeklyTotalMode mode) {
  return switch (mode) {
    WeeklyTotalMode.volume => formatCompactNumber(value),
    WeeklyTotalMode.sets => formatCommaInt(value.round()),
    WeeklyTotalMode.time => _formatHoursAxis(value),
  };
}

String formatWeeklyTotalFootnote(WeeklyTotalMode mode) {
  return switch (mode) {
    WeeklyTotalMode.volume =>
      'Volume is weight × reps, added up over every set, in kg.',
    WeeklyTotalMode.sets => 'Completed sets logged each week.',
    WeeklyTotalMode.time => 'Total time spent training each week.',
  };
}

String formatWeeklyTotalAverageLabel(double average, WeeklyTotalMode mode) {
  return switch (mode) {
    WeeklyTotalMode.volume => 'average ${formatCompactNumber(average)}',
    WeeklyTotalMode.sets => 'average ${formatDecimalOrInt(average)}',
    WeeklyTotalMode.time =>
      'average ${formatDurationHoursMinutes(average.round())}',
  };
}

String buildWeeklyTotalsSemanticLabel({
  required List<WorkoutWeekStats> slicedWeeks,
  required WeeklyTotalMode mode,
  required TrainingRange range,
  required double? average,
}) {
  final lastFull = lastFullWeek(slicedWeeks);
  final parts = <String>['Weekly ${mode.label.toLowerCase()}', range.label];
  if (lastFull != null) {
    final val = weeklyModeValue(lastFull, mode);
    final unit = switch (mode) {
      WeeklyTotalMode.volume => '${formatCommaInt(val.round())} kg',
      WeeklyTotalMode.sets => pluralize(val.round(), 'set'),
      WeeklyTotalMode.time => formatDurationHoursMinutes(val.round()),
    };
    parts.add('last full week $unit');
  }
  if (average != null) {
    final avgText = switch (mode) {
      WeeklyTotalMode.volume => '${formatCommaInt(average.round())} kg',
      WeeklyTotalMode.sets => '${formatDecimalOrInt(average)} sets',
      WeeklyTotalMode.time => formatDurationHoursMinutes(average.round()),
    };
    parts.add('average $avgText');
  }
  return '${parts.join(', ')}.';
}

String formatMuscleLabel(String key) {
  try {
    return MuscleGroup.fromKey(key).label;
  } on FormatException {
    final spaced = key.replaceAll('_', ' ').trim();
    if (spaced.isEmpty) return key;
    return '${spaced[0].toUpperCase()}${spaced.substring(1)}';
  }
}

String buildMuscleRowSemanticLabel({
  required String muscleGroup,
  required int sets7d,
  required double? avgSets4w,
}) {
  final name = formatMuscleLabel(muscleGroup);
  final setsText = pluralize(sets7d, 'set');
  if (avgSets4w == null) return '$name, $setsText';
  return '$name, $setsText, usually ${formatDecimalOrInt(avgSets4w)}';
}

String formatMonthTitle(DateTime displayedMonth, DateTime today) {
  final name = _monthNames[displayedMonth.month - 1];
  if (displayedMonth.year == today.year) return name;
  return '$name ${displayedMonth.year}';
}

bool canGoNextMonth(DateTime displayedMonth, DateTime today) {
  final current = DateTime(today.year, today.month);
  final shown = DateTime(displayedMonth.year, displayedMonth.month);
  return shown.isBefore(current);
}

bool canGoPreviousMonth(DateTime displayedMonth, DateTime? firstWorkoutDate) {
  if (firstWorkoutDate == null) return false;
  final first = DateTime(firstWorkoutDate.year, firstWorkoutDate.month);
  final shown = DateTime(displayedMonth.year, displayedMonth.month);
  return shown.isAfter(first);
}

/// Returns Monday-first calendar cells for [month], padded with nulls so the
/// length is a multiple of 7.
List<DateTime?> buildMonthGridCells(DateTime month) {
  final firstOfMonth = DateTime(month.year, month.month, 1);
  final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
  final leadingNulls = firstOfMonth.weekday - DateTime.monday;
  final cells = <DateTime?>[
    for (var i = 0; i < leadingNulls; i++) null,
    for (var d = 1; d <= daysInMonth; d++) DateTime(month.year, month.month, d),
  ];
  while (cells.length % 7 != 0) {
    cells.add(null);
  }
  return cells;
}

String formatMonthFooter({
  required DateTime displayedMonth,
  required DateTime today,
  required int trainedCount,
}) {
  final isCurrentMonth =
      displayedMonth.year == today.year && displayedMonth.month == today.month;
  if (isCurrentMonth) {
    if (trainedCount == 0) return 'No workouts this month yet.';
    return 'Trained ${pluralize(trainedCount, 'day')} this month. Tap a day to see the workout.';
  }
  final label = formatMonthTitle(displayedMonth, today);
  if (trainedCount == 0) return 'No workouts in $label.';
  return 'Trained ${pluralize(trainedCount, 'day')} in $label.';
}

String formatCalendarDaySemanticLabel(DateTime day, {required bool isTrained}) {
  final weekday = _weekdayNames[day.weekday - 1];
  final month = _monthNames[day.month - 1];
  return '$weekday ${day.day} $month, ${isTrained ? 'trained' : 'not trained'}';
}

/// Builds weekly average steps-a-day slots (only averaging logged days).
/// Empty weeks stay null (a gap, never zero).
List<MetricBarSlot> buildWeeklyStepsSlots({
  required List<StepDay> steps,
  required DateTime today,
  required TrainingRange range,
}) {
  final thisMonday = weekStartMonday(today);
  final weekCount = range.weeks;
  final firstMonday = stepCalendarDay(thisMonday, -(weekCount - 1) * 7);

  final byWeek = <DateTime, List<int>>{};
  for (final s in steps) {
    final d = parseWireDate(s.date);
    final ws = weekStartMonday(d);
    byWeek.putIfAbsent(ws, () => []).add(s.stepCount);
  }

  return [
    for (var w = 0; w < weekCount; w++)
      () {
        final ws = stepCalendarDay(firstMonday, w * 7);
        final counts = byWeek[ws];
        final value = (counts == null || counts.isEmpty)
            ? null
            : counts.fold<int>(0, (a, b) => a + b) / counts.length;
        return MetricBarSlot(
          date: ws,
          value: value,
          highlighted: w == weekCount - 2,
        );
      }(),
  ];
}

/// Builds weekly total cardio minutes slots. Empty weeks stay null (a gap).
List<MetricBarSlot> buildWeeklyCardioSlots({
  required List<CardioSession> sessions,
  required DateTime today,
  required TrainingRange range,
}) {
  final thisMonday = weekStartMonday(today);
  final weekCount = range.weeks;
  final firstMonday = stepCalendarDay(thisMonday, -(weekCount - 1) * 7);

  final byWeek = <DateTime, int>{};
  for (final s in sessions) {
    final d = parseWireDate(s.date);
    final ws = weekStartMonday(d);
    byWeek[ws] = (byWeek[ws] ?? 0) + s.durationMinutes;
  }

  return [
    for (var w = 0; w < weekCount; w++)
      () {
        final ws = stepCalendarDay(firstMonday, w * 7);
        final total = byWeek[ws];
        return MetricBarSlot(
          date: ws,
          value: total?.toDouble(),
          highlighted: w == weekCount - 2,
        );
      }(),
  ];
}

String formatStepsCardioFooter({
  required StepsCardioMode mode,
  required List<MetricBarSlot> slots,
}) {
  final lastFull = slots.length >= 2 ? slots[slots.length - 2].value : null;
  if (mode == StepsCardioMode.steps) {
    if (lastFull == null) {
      return 'Average steps a day. Nothing logged last week.';
    }
    return 'Average steps a day. Last week: ${formatCommaInt(lastFull.round())}.';
  }
  if (lastFull == null) {
    return 'Cardio minutes. Nothing logged last week.';
  }
  return 'Cardio minutes. Last week: ${formatCommaInt(lastFull.round())}.';
}

String buildStepsCardioSemanticLabel({
  required StepsCardioMode mode,
  required TrainingRange range,
  required List<MetricBarSlot> slots,
  required int? stepGoal,
}) {
  final logged = [
    for (final s in slots)
      if (s.value != null) s.value!,
  ];
  final lastFull = slots.length >= 2 ? slots[slots.length - 2].value : null;
  if (mode == StepsCardioMode.steps) {
    final parts = <String>[
      'Average steps a day',
      range.label,
      '${pluralize(logged.length, 'week')} logged',
    ];
    if (lastFull != null) {
      parts.add('last week ${formatCommaInt(lastFull.round())} steps');
    }
    if (stepGoal != null) {
      parts.add('goal ${formatCommaInt(stepGoal)} steps');
    }
    return '${parts.join(', ')}.';
  }
  final parts = <String>[
    'Cardio minutes by week',
    range.label,
    '${pluralize(logged.length, 'week')} logged',
  ];
  if (lastFull != null) {
    parts.add('last week ${pluralize(lastFull.round(), 'minute')}');
  }
  return '${parts.join(', ')}.';
}
