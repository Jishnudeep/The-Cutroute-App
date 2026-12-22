import '../../core/utils/date_formatting.dart';
import '../../core/utils/pluralize.dart';
import '../../core/widgets/metric_charts.dart';
import '../profile/profile_models.dart';
import '../weight/weight_logic.dart';
import 'nutrition_models.dart';

enum FoodRange {
  weeks4('4 weeks'),
  weeks12('12 weeks'),
  year1('1 year');

  final String label;
  const FoodRange(this.label);
}

class FoodLast7Summary {
  final int daysLogged;
  final int avgCalories;
  final int avgProteinG;
  final int avgCarbsG;
  final int avgFatG;
  final int? avgFiberG;
  final int totalMeals;
  final int fiberMeals;

  const FoodLast7Summary({
    required this.daysLogged,
    required this.avgCalories,
    required this.avgProteinG,
    required this.avgCarbsG,
    required this.avgFatG,
    required this.avgFiberG,
    required this.totalMeals,
    required this.fiberMeals,
  });
}

/// Returns the Monday of the week containing [day] (weeks run Monday–Sunday).
DateTime foodWeekStart(DateTime day) {
  final d = stripTime(day);
  return stepCalendarDay(d, -(d.weekday - DateTime.monday));
}

/// Inclusive day count from the Monday 51 weeks before this week's Monday
/// through [today], covering every Food range in one request.
int foodDailyQueryDays(DateTime today) {
  final d = stripTime(today);
  return 51 * 7 + d.weekday;
}

/// Excludes [today] and any future-dated entries (today isn't finished yet).
List<DailyMealTotal> excludeTodayAndFuture(
  List<DailyMealTotal> days,
  DateTime today,
) {
  final t = stripTime(today);
  return [
    for (final d in days)
      if (stripTime(d.date).isBefore(t)) d,
  ];
}

/// True when [allDays] contains at least one logged meal on [today].
bool hasMealsToday(List<DailyMealTotal> allDays, DateTime today) {
  final t = stripTime(today);
  return allDays.any((d) => stripTime(d.date) == t && d.mealCount > 0);
}

/// Computes averages over logged days within the 7 full days before [today].
/// Returns null when nothing was logged in those 7 days.
FoodLast7Summary? computeFoodLast7Summary(
  List<DailyMealTotal> allDays,
  DateTime today,
) {
  final t = stripTime(today);
  final start = stepCalendarDay(t, -7);
  final last7 = [
    for (final d in allDays)
      if (!stripTime(d.date).isBefore(start) && stripTime(d.date).isBefore(t))
        d,
  ];
  if (last7.isEmpty) return null;

  final count = last7.length;
  final avgCalories = (last7.fold<int>(0, (s, d) => s + d.calories) / count)
      .round();
  final avgProteinG =
      (last7.fold<double>(0.0, (s, d) => s + d.proteinG) / count).round();
  final avgCarbsG = (last7.fold<double>(0.0, (s, d) => s + d.carbsG) / count)
      .round();
  final avgFatG = (last7.fold<double>(0.0, (s, d) => s + d.fatG) / count)
      .round();

  final totalMeals = last7.fold<int>(0, (s, d) => s + d.mealCount);
  final fiberMeals = last7.fold<int>(0, (s, d) => s + d.fiberMealCount);
  final fiberDays = [
    for (final d in last7)
      if (d.fiberMealCount > 0 && d.fiberG != null) d,
  ];
  final int? avgFiberG = (fiberMeals == 0 || fiberDays.isEmpty)
      ? null
      : (fiberDays.fold<double>(0.0, (s, d) => s + d.fiberG!) /
                fiberDays.length)
            .round();

  return FoodLast7Summary(
    daysLogged: count,
    avgCalories: avgCalories,
    avgProteinG: avgProteinG,
    avgCarbsG: avgCarbsG,
    avgFatG: avgFatG,
    avgFiberG: avgFiberG,
    totalMeals: totalMeals,
    fiberMeals: fiberMeals,
  );
}

/// Builds chart bar slots for [range], with null values representing gaps.
/// Today is excluded everywhere. On 4 weeks, the last 7 days are highlighted;
/// on weekly ranges, the last full week (penultimate slot) is highlighted.
List<MetricBarSlot> buildFoodChartSlots({
  required List<DailyMealTotal> allDays,
  required DateTime today,
  required FoodRange range,
  required double Function(DailyMealTotal) selector,
}) {
  final t = stripTime(today);
  final byDate = <DateTime, DailyMealTotal>{
    for (final d in excludeTodayAndFuture(allDays, t)) stripTime(d.date): d,
  };

  if (range == FoodRange.weeks4) {
    final start = stepCalendarDay(t, -28);
    return [
      for (var i = 0; i < 28; i++)
        () {
          final date = stepCalendarDay(start, i);
          final entry = byDate[date];
          return MetricBarSlot(
            date: date,
            value: entry == null ? null : selector(entry),
            highlighted: i >= 21,
          );
        }(),
    ];
  }

  final weekCount = range == FoodRange.weeks12 ? 12 : 52;
  final thisMonday = foodWeekStart(t);
  final firstMonday = stepCalendarDay(thisMonday, -(weekCount - 1) * 7);

  return [
    for (var w = 0; w < weekCount; w++)
      () {
        final weekStart = stepCalendarDay(firstMonday, w * 7);
        final weekEntries = <DailyMealTotal>[];
        for (var offset = 0; offset < 7; offset++) {
          final entry = byDate[stepCalendarDay(weekStart, offset)];
          if (entry != null) weekEntries.add(entry);
        }
        final value = weekEntries.isEmpty
            ? null
            : weekEntries.fold<double>(0.0, (s, d) => s + selector(d)) /
                  weekEntries.length;
        return MetricBarSlot(
          date: weekStart,
          value: value,
          highlighted: w == weekCount - 2,
        );
      }(),
  ];
}

bool hasAnyTargets(Profile? profile) {
  if (profile == null) return false;
  return profile.dailyCalorieTarget != null ||
      profile.dailyProteinTargetG != null ||
      profile.dailyCarbsTargetG != null ||
      profile.dailyFatTargetG != null;
}

String formatHeroCaloriesSubtitle(int avgCalories, int? calorieTarget) {
  const base = 'a day over the last 7 days';
  if (calorieTarget == null) return base;
  final diff = avgCalories - calorieTarget;
  if (diff == 0) return '$base, on target';
  if (diff > 0) return '$base, ${formatCommaInt(diff)} over target';
  return '$base, ${formatCommaInt(-diff)} under target';
}

String formatFiberSubtitle(FoodLast7Summary summary) {
  if (summary.fiberMeals == 0 || summary.avgFiberG == null) {
    return 'No meals had fiber filled in';
  }
  return 'from the ${summary.fiberMeals} of ${pluralize(summary.totalMeals, 'meal')} with fiber filled in';
}

String formatFoodNoDataForRange(FoodRange range) =>
    'No meals logged in the last ${range.label}.';

String formatCalorieTargetLabel(int target) =>
    'Target ${formatCommaInt(target)}';

String formatGramTargetLabel(int target) =>
    'Target ${formatCommaInt(target)} g';

String formatMacroTargetSubtitle(int target) =>
    'target ${formatCommaInt(target)} g';

String formatFoodWeightTrend(double weeklyRateKg) =>
    formatSignedWeightChange(weeklyRateKg);

String buildFoodChartSemanticLabel({
  required String metricName,
  required FoodRange range,
  required List<MetricBarSlot> slots,
  required int? target,
  required String unit,
}) {
  final logged = [
    for (final s in slots)
      if (s.value != null) s.value!,
  ];
  final countUnit = range == FoodRange.weeks4 ? 'day' : 'week';
  final parts = <String>[
    metricName,
    range.label,
    '${pluralize(logged.length, countUnit)} logged',
  ];
  if (logged.isNotEmpty) {
    final avg = (logged.fold<double>(0.0, (a, b) => a + b) / logged.length)
        .round();
    final latest = logged.last.round();
    parts.add('average ${formatCommaInt(avg)} $unit');
    parts.add('latest ${formatCommaInt(latest)} $unit');
  }
  if (target != null) {
    parts.add('target ${formatCommaInt(target)} $unit');
  }
  return '${parts.join(', ')}.';
}
