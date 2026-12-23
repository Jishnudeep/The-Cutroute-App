import '../nutrition/nutrition_logic.dart';
import '../nutrition/nutrition_models.dart';
import '../profile/profile_models.dart';

const int maxTodayLookbackDays = 29;

const List<String> _weekdayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

DateTime earliestSelectableTodayDay(DateTime today) =>
    stepCalendarDay(stripTime(today), -maxTodayLookbackDays);

bool canGoPreviousDay(DateTime selectedDay, DateTime today) =>
    stripTime(selectedDay).isAfter(earliestSelectableTodayDay(today));

bool canGoNextDay(DateTime selectedDay, DateTime today) =>
    stripTime(selectedDay).isBefore(stripTime(today));

String formatTodayHeaderTitle(DateTime day, DateTime today) {
  final d = stripTime(day);
  final t = stripTime(today);
  if (d == t) return 'Today';
  if (d == stepCalendarDay(t, -1)) return 'Yesterday';
  return formatShortWeekdayDayMonth(d);
}

String? profileAvatarInitial(Profile? profile) {
  if (profile == null) return null;
  final name = profile.name?.trim() ?? '';
  if (name.isNotEmpty) {
    return name.substring(0, 1).toUpperCase();
  }
  final email = profile.email?.trim() ?? '';
  if (email.isNotEmpty) {
    return email.substring(0, 1).toUpperCase();
  }
  return null;
}

class TodayWeekStripDay {
  final DateTime date;
  final String weekdayLetter;
  final bool hasFoodLogged;
  final bool isSelected;
  final String semanticsLabel;

  const TodayWeekStripDay({
    required this.date,
    required this.weekdayLetter,
    required this.hasFoodLogged,
    required this.isSelected,
    required this.semanticsLabel,
  });
}

List<TodayWeekStripDay> buildTodayWeekStrip({
  required DateTime today,
  required DateTime selectedDay,
  required List<DailyMealTotal> dailyTotals,
}) {
  final normalizedToday = stripTime(today);
  final normalizedSelected = stripTime(selectedDay);
  final loggedDates = <DateTime>{
    for (final entry in dailyTotals)
      if (entry.mealCount > 0) stripTime(entry.date),
  };

  return [
    for (var offset = -6; offset <= 0; offset++)
      () {
        final day = stepCalendarDay(normalizedToday, offset);
        final hasFood = loggedDates.contains(day);
        final statusText = hasFood ? 'food logged' : 'no food logged';
        return TodayWeekStripDay(
          date: day,
          weekdayLetter: _weekdayLetters[day.weekday - 1],
          hasFoodLogged: hasFood,
          isSelected: day == normalizedSelected,
          semanticsLabel: '${formatFullDayName(day)}, $statusText',
        );
      }(),
  ];
}

class TodayFigure {
  final String primary;
  final String secondary;
  final String? note;
  final double? share;
  final String semanticsLabel;

  const TodayFigure({
    required this.primary,
    required this.secondary,
    this.note,
    this.share,
    required this.semanticsLabel,
  });
}

class TodayMinorMacro {
  final String label;
  final double? share;
  final String semanticsLabel;

  const TodayMinorMacro({
    required this.label,
    this.share,
    required this.semanticsLabel,
  });
}

class TodayStatusCardData {
  final TodayFigure calories;
  final TodayFigure protein;
  final TodayMinorMacro carbs;
  final TodayMinorMacro fat;

  const TodayStatusCardData({
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
  });
}

/// Builds the display data for Today's status card. Returns null when no
/// calorie target is set so the screen can show "Set your daily targets".
TodayStatusCardData? buildTodayStatusCardData(DailySummary summary) {
  final budget = computeDailyCalorieBudget(summary);
  if (budget == null) return null;

  final budgetText = formatCommaInt(budget.budget);
  final kcalPrimary = formatCommaInt(budget.diff);
  final kcalSecondary = budget.isOver
      ? 'kcal over your $budgetText'
      : 'kcal left of $budgetText';
  final kcalNote = budget.cardioNote;
  final kcalSemantics = kcalNote != null
      ? '$kcalPrimary $kcalSecondary, $kcalNote'
      : '$kcalPrimary $kcalSecondary';

  final consumed = summary.consumed;
  final proTarget = summary.targets?.dailyProteinTargetG;
  final TodayFigure protein;
  if (proTarget == null) {
    final eatenText = '${formatMacroGrams(consumed.proteinG)} g';
    protein = TodayFigure(
      primary: eatenText,
      secondary: 'protein eaten',
      share: null,
      semanticsLabel: '$eatenText protein eaten',
    );
  } else {
    final isOver = consumed.proteinG > proTarget;
    final diff = isOver
        ? consumed.proteinG - proTarget
        : proTarget - consumed.proteinG;
    final primary = '${formatMacroGrams(diff)} g';
    final secondary = isOver
        ? 'protein over your ${formatCommaInt(proTarget)} g'
        : 'protein left of ${formatCommaInt(proTarget)} g';
    protein = TodayFigure(
      primary: primary,
      secondary: secondary,
      share: macroProgressShare(consumed.proteinG, proTarget),
      semanticsLabel: '$primary $secondary',
    );
  }

  return TodayStatusCardData(
    calories: TodayFigure(
      primary: kcalPrimary,
      secondary: kcalSecondary,
      note: kcalNote,
      share: budget.share,
      semanticsLabel: kcalSemantics,
    ),
    protein: protein,
    carbs: _buildMinorMacro(
      'Carbs',
      consumed.carbsG,
      summary.targets?.dailyCarbsTargetG,
    ),
    fat: _buildMinorMacro(
      'Fat',
      consumed.fatG,
      summary.targets?.dailyFatTargetG,
    ),
  );
}

TodayMinorMacro _buildMinorMacro(String name, double eatenG, int? targetG) {
  final eatenText = formatMacroGrams(eatenG);
  if (targetG == null) {
    final label = '$name $eatenText g';
    return TodayMinorMacro(label: label, share: null, semanticsLabel: label);
  }
  final label = '$name $eatenText of ${formatCommaInt(targetG)} g';
  return TodayMinorMacro(
    label: label,
    share: macroProgressShare(eatenG, targetG),
    semanticsLabel: label,
  );
}
