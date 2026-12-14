import 'nutrition_models.dart';

const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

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

DateTime stripTime(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

/// Formats a local calendar date as `yyyy-MM-dd` without UTC conversion.
String formatWireDate(DateTime localDate) {
  final y = localDate.year.toString().padLeft(4, '0');
  final m = localDate.month.toString().padLeft(2, '0');
  final d = localDate.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime parseWireDate(String yyyyMmDd) {
  final parts = yyyyMmDd.split('-');
  if (parts.length != 3) {
    throw FormatException('Expected yyyy-MM-dd date, got "$yyyyMmDd"');
  }
  return DateTime(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
}

/// Steps by calendar days using `DateTime(y, m, d + delta)` to avoid DST
/// 23/25-hour duration shifts.
DateTime stepCalendarDay(DateTime day, int delta) =>
    DateTime(day.year, day.month, day.day + delta);

String formatDayLabel(DateTime day, DateTime today) {
  final d = stripTime(day);
  final t = stripTime(today);
  if (d == t) return 'Today';
  if (d == stepCalendarDay(t, -1)) return 'Yesterday';
  final base =
      '${_weekdayNames[d.weekday - 1]} ${d.day} ${_monthNames[d.month - 1]}';
  if (d.year != t.year) {
    return '$base ${d.year}';
  }
  return base;
}

MealType suggestedMealTypeForTime(DateTime localNow) {
  final hour = localNow.hour;
  if (hour < 11) return MealType.breakfast;
  if (hour < 16) return MealType.lunch;
  if (hour < 18) return MealType.snack;
  return MealType.dinner;
}

String formatCommaInt(int value) {
  final negative = value < 0;
  final digits = value.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final posFromRight = digits.length - i;
    if (i > 0 && posFromRight % 3 == 0) {
      buf.write(',');
    }
    buf.write(digits[i]);
  }
  return negative ? '-$buf' : buf.toString();
}

String formatMacroGrams(double value) {
  final rounded = roundMacroGrams(value);
  if (rounded == rounded.truncateToDouble()) {
    return rounded.toInt().toString();
  }
  return rounded.toStringAsFixed(1);
}

/// Advisory hint when macro-implied calories (`4P + 4C + 9F`) differ from
/// entered calories by at least 15% of entered calories AND at least 25 kcal.
String? macroCalorieMismatchHint({
  required int calories,
  required double proteinG,
  required double carbsG,
  required double fatG,
}) {
  final implied = 4 * proteinG + 4 * carbsG + 9 * fatG;
  final gap = (implied - calories).abs();
  if (gap >= 25.0 && gap >= calories * 0.15) {
    final impliedCalories = implied.round();
    return 'These amounts add up to about ${formatCommaInt(impliedCalories)} kcal. '
        'You entered ${formatCommaInt(calories)}. Worth a quick check.';
  }
  return null;
}

/// Share of [target] eaten (`0.0..1.0`). Zero targets never divide by zero.
double macroProgressShare(double eaten, int target) {
  if (target <= 0) {
    return eaten > 0 ? 1.0 : 0.0;
  }
  return (eaten / target).clamp(0.0, 1.0);
}

String formatMealMacrosSubtitle(Meal meal) {
  final parts = <String>[
    if (meal.proteinG != null) '${formatMacroGrams(meal.proteinG!)} g protein',
    if (meal.carbsG != null) '${formatMacroGrams(meal.carbsG!)} g carbs',
    if (meal.fatG != null) '${formatMacroGrams(meal.fatG!)} g fat',
  ];
  return parts.join(', ');
}

class MealGroup {
  final String heading;
  final List<Meal> meals;

  const MealGroup({required this.heading, required this.meals});
}

List<MealGroup> groupMealsForDisplay(List<Meal> meals) {
  final groups = <MealGroup>[];
  for (final type in MealType.values) {
    final matching = meals.where((m) => m.mealType == type).toList();
    if (matching.isNotEmpty) {
      groups.add(MealGroup(heading: type.headingLabel, meals: matching));
    }
  }
  final other = meals.where((m) => m.mealType == null).toList();
  if (other.isNotEmpty) {
    groups.add(MealGroup(heading: 'Other', meals: other));
  }
  return groups;
}
