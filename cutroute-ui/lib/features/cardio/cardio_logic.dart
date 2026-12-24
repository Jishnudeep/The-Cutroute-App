import '../../core/utils/date_formatting.dart';
import '../../core/utils/pluralize.dart';
import 'cardio_models.dart';

export '../../core/utils/date_formatting.dart';

class CardioDaySummary {
  final DateTime date;
  final String wireDate;
  final int cardioMinutes;
  final int sessionCount;
  final int? steps;

  const CardioDaySummary({
    required this.date,
    required this.wireDate,
    required this.cardioMinutes,
    required this.sessionCount,
    required this.steps,
  });
}

class CardioWeekSummary {
  final List<CardioDaySummary> days;
  final int maxDayMinutes;
  final int totalMinutes;
  final int totalSessions;
  final int totalSteps;
  final int stepsDaysEntered;
  final int caloriesBurnedTotal;
  final int caloriesSessionCount;

  const CardioWeekSummary({
    required this.days,
    required this.maxDayMinutes,
    required this.totalMinutes,
    required this.totalSessions,
    required this.totalSteps,
    required this.stepsDaysEntered,
    required this.caloriesBurnedTotal,
    required this.caloriesSessionCount,
  });
}

/// Builds the 7-day summary (today and the 6 days before it, oldest to newest)
/// cut strictly on the phone's local calendar day.
CardioWeekSummary buildCardioWeekSummary({
  required List<CardioSession> sessions,
  required List<StepDay> steps,
  required DateTime today,
}) {
  final normalizedToday = stripTime(today);
  final stepByDate = <String, int>{};
  for (final s in steps) {
    stepByDate[s.date] = s.stepCount;
  }

  final minutesByDate = <String, int>{};
  final countByDate = <String, int>{};
  final weekDates = <String>{};
  final days = <CardioDaySummary>[];

  for (var offset = -6; offset <= 0; offset++) {
    final day = stepCalendarDay(normalizedToday, offset);
    final wire = formatWireDate(day);
    weekDates.add(wire);
    minutesByDate[wire] = 0;
    countByDate[wire] = 0;
  }

  var caloriesBurnedTotal = 0;
  var caloriesSessionCount = 0;
  for (final session in sessions) {
    if (!weekDates.contains(session.date)) continue;
    minutesByDate[session.date] =
        (minutesByDate[session.date] ?? 0) + session.durationMinutes;
    countByDate[session.date] = (countByDate[session.date] ?? 0) + 1;
    if (session.caloriesBurned != null) {
      caloriesBurnedTotal += session.caloriesBurned!;
      caloriesSessionCount++;
    }
  }

  var maxDayMinutes = 0;
  var totalMinutes = 0;
  var totalSessions = 0;
  var totalSteps = 0;
  var stepsDaysEntered = 0;

  for (var offset = -6; offset <= 0; offset++) {
    final day = stepCalendarDay(normalizedToday, offset);
    final wire = formatWireDate(day);
    final mins = minutesByDate[wire] ?? 0;
    final count = countByDate[wire] ?? 0;
    final daySteps = stepByDate[wire];

    if (mins > maxDayMinutes) maxDayMinutes = mins;
    totalMinutes += mins;
    totalSessions += count;
    if (daySteps != null) {
      totalSteps += daySteps;
      stepsDaysEntered++;
    }

    days.add(
      CardioDaySummary(
        date: day,
        wireDate: wire,
        cardioMinutes: mins,
        sessionCount: count,
        steps: daySteps,
      ),
    );
  }

  return CardioWeekSummary(
    days: days,
    maxDayMinutes: maxDayMinutes,
    totalMinutes: totalMinutes,
    totalSessions: totalSessions,
    totalSteps: totalSteps,
    stepsDaysEntered: stepsDaysEntered,
    caloriesBurnedTotal: caloriesBurnedTotal,
    caloriesSessionCount: caloriesSessionCount,
  );
}

/// Number of calendar days shown in "Recent sessions" (today and the 29 days before it).
const int recentCardioWindowDays = 30;

DateTime recentCardioWindowStart(DateTime today) =>
    stepCalendarDay(stripTime(today), -(recentCardioWindowDays - 1));

/// Filters sessions to the last 30 calendar days on the phone's clock
/// (`today - 29` through `today`), ordered newest first.
List<CardioSession> filterRecentSessions(
  List<CardioSession> sessions,
  DateTime today,
) {
  final normalizedToday = stripTime(today);
  final start = recentCardioWindowStart(normalizedToday);
  final filtered = <CardioSession>[];
  for (final s in sessions) {
    final parsed = _tryParseWireDate(s.date);
    if (parsed == null) continue;
    if (!parsed.isBefore(start) && !parsed.isAfter(normalizedToday)) {
      filtered.add(s);
    }
  }
  filtered.sort((a, b) {
    final dateCmp = b.date.compareTo(a.date);
    if (dateCmp != 0) return dateCmp;
    return b.createdAt.compareTo(a.createdAt);
  });
  return filtered;
}

DateTime? _tryParseWireDate(String value) {
  try {
    return parseWireDate(value);
  } catch (_) {
    return null;
  }
}

int? stepsForDay(List<StepDay>? steps, DateTime day) {
  if (steps == null) return null;
  final wire = formatWireDate(stripTime(day));
  for (final s in steps) {
    if (s.date == wire) return s.stepCount;
  }
  return null;
}

String formatDistanceKm(double km) {
  final rounded = roundDistanceKm(km);
  if (rounded == rounded.truncateToDouble()) {
    return rounded.toInt().toString();
  }
  final twoDecimals = rounded.toStringAsFixed(2);
  if (twoDecimals.endsWith('0')) {
    return twoDecimals.substring(0, twoDecimals.length - 1);
  }
  return twoDecimals;
}

String formatWeekDaySemanticsLabel(
  CardioDaySummary day, {
  bool hasSessions = true,
  bool hasSteps = true,
}) {
  final datePart = formatFullDayName(day.date);
  final parts = <String>[
    if (hasSessions)
      day.cardioMinutes == 0
          ? 'no cardio'
          : '${formatCommaInt(day.cardioMinutes)} ${day.cardioMinutes == 1 ? 'minute' : 'minutes'}',
    if (hasSteps)
      day.steps == null
          ? 'steps not typed in'
          : '${formatCommaInt(day.steps!)} ${day.steps == 1 ? 'step' : 'steps'}',
  ];
  if (parts.isEmpty) return datePart;
  return '$datePart: ${parts.join(', ')}';
}

String formatWeekMinutesSummary(int totalMinutes, int totalSessions) {
  if (totalSessions == 0) {
    return 'No sessions in these 7 days.';
  }
  final minsWord = totalMinutes == 1 ? 'minute' : 'minutes';
  return '${formatCommaInt(totalMinutes)} $minsWord in ${pluralize(totalSessions, 'session')}';
}

String formatWeekStepsSummary(int totalSteps, int daysEntered) {
  if (daysEntered == 0) {
    return 'No steps typed in.';
  }
  final stepsWord = totalSteps == 1 ? 'step' : 'steps';
  return '${formatCommaInt(totalSteps)} $stepsWord over ${pluralize(daysEntered, 'day')}';
}

String? formatWeekCaloriesCopy({
  required int caloriesTotal,
  required int sessionCount,
  bool? cardioAddsToBudget,
}) {
  if (sessionCount <= 0) return null;
  final firstSentence =
      'Calories burned: ${formatCommaInt(caloriesTotal)} kcal '
      '(from the ${pluralize(sessionCount, 'session')} where you entered them).';
  if (cardioAddsToBudget == null) return firstSentence;
  final secondSentence = cardioAddsToBudget
      ? "They raise that day's calorie budget."
      : "This doesn't change your food allowance.";
  return '$firstSentence $secondSentence';
}
