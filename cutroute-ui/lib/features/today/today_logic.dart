import '../../core/models/muscle_group.dart';
import '../../core/utils/pluralize.dart';
import '../cardio/cardio_logic.dart';
import '../cardio/cardio_models.dart';
import '../nutrition/nutrition_logic.dart';
import '../nutrition/nutrition_models.dart';
import '../profile/profile_models.dart';
import '../recovery/recovery_logic.dart';
import '../routines/routine_models.dart';
import '../weight/weight_logic.dart';
import '../weight/weight_models.dart';
import '../workouts/dropset_logic.dart';
import '../workouts/workout_models.dart';

const int maxTodayLookbackDays = 29;
const String _nbsp = '\u00A0';

String _plainSpaces(String text) => text.replaceAll(_nbsp, ' ');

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
/// On past days, "left" becomes "under your" and exact matches say "on target".
TodayStatusCardData? buildTodayStatusCardData(
  DailySummary summary, {
  bool isPastDay = false,
}) {
  final budget = computeDailyCalorieBudget(summary);
  if (budget == null) return null;

  final budgetText = formatCommaInt(budget.budget);
  final String kcalPrimary;
  final String kcalSecondary;
  if (isPastDay && budget.eaten == budget.budget) {
    kcalPrimary = '0';
    kcalSecondary = 'on target';
  } else {
    kcalPrimary = formatCommaInt(budget.diff);
    if (budget.isOver) {
      kcalSecondary = 'kcal over your $budgetText';
    } else {
      kcalSecondary = isPastDay
          ? 'kcal under your $budgetText'
          : 'kcal left of $budgetText';
    }
  }
  final kcalNote = budget.includesCardio
      ? 'includes ${formatCommaInt(budget.cardioAddedKcal)}${_nbsp}kcal from cardio'
      : null;
  final kcalSemantics = _plainSpaces(
    kcalNote != null
        ? '$kcalPrimary $kcalSecondary, $kcalNote'
        : '$kcalPrimary $kcalSecondary',
  );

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
  } else if (isPastDay) {
    // Compare rounded displayed grams so a past day never reads "0 g under".
    final roundedEaten = roundMacroGrams(consumed.proteinG);
    final targetDouble = proTarget.toDouble();
    final share = macroProgressShare(consumed.proteinG, proTarget);
    if (roundedEaten == targetDouble) {
      protein = TodayFigure(
        primary: '0 g',
        secondary: 'on target',
        share: share,
        semanticsLabel: '0 g on target',
      );
    } else {
      final isOver = roundedEaten > targetDouble;
      final diff = (roundedEaten - targetDouble).abs();
      final primary = '${formatMacroGrams(diff)} g';
      final secondary = isOver
          ? 'protein over your ${formatCommaInt(proTarget)}${_nbsp}g'
          : 'protein under your ${formatCommaInt(proTarget)}${_nbsp}g';
      protein = TodayFigure(
        primary: primary,
        secondary: secondary,
        share: share,
        semanticsLabel: _plainSpaces('$primary $secondary'),
      );
    }
  } else {
    final isOver = consumed.proteinG > proTarget;
    final diff = isOver
        ? consumed.proteinG - proTarget
        : proTarget - consumed.proteinG;
    final primary = '${formatMacroGrams(diff)} g';
    final secondary = isOver
        ? 'protein over your ${formatCommaInt(proTarget)}${_nbsp}g'
        : 'protein left of ${formatCommaInt(proTarget)}${_nbsp}g';
    protein = TodayFigure(
      primary: primary,
      secondary: secondary,
      share: macroProgressShare(consumed.proteinG, proTarget),
      semanticsLabel: _plainSpaces('$primary $secondary'),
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
    final label = '$name $eatenText${_nbsp}g';
    return TodayMinorMacro(
      label: label,
      share: null,
      semanticsLabel: _plainSpaces(label),
    );
  }
  final label = '$name $eatenText of ${formatCommaInt(targetG)}${_nbsp}g';
  return TodayMinorMacro(
    label: label,
    share: macroProgressShare(eatenG, targetG),
    semanticsLabel: _plainSpaces(label),
  );
}

/// Picks the meal type for Today's Next meal row. If a meal of the current
/// time's type is already logged on [today], switches to [MealType.snack].
/// Pass null for [meals] while loading or on error to keep the time's type.
MealType resolveNextMealType({
  required DateTime localNow,
  required DateTime today,
  required List<Meal>? meals,
}) {
  final suggested = suggestedMealTypeForTime(localNow);
  if (meals == null) return suggested;
  final todayWire = formatWireDate(stripTime(today));
  final alreadyLogged = meals.any(
    (m) => m.date == todayWire && m.mealType == suggested,
  );
  return alreadyLogged ? MealType.snack : suggested;
}

/// From 18:00 onwards, "Review my day" becomes the most prominent action on
/// Today and Start/Resume becomes outlined.
bool isEveningReviewPrimary(DateTime localNow) => localNow.hour >= 18;

int _muscleOrder(MuscleGroup g) => MuscleGroup.values.indexOf(g);

String formatWorkoutRecoveryHint({
  required Routine routine,
  required List<MuscleRecovery>? recovery,
}) {
  final base = pluralize(routine.exercises.length, 'exercise');
  if (recovery == null || recovery.isEmpty) return base;

  final routineMuscles = {for (final ex in routine.exercises) ex.muscleGroup};
  final estimated = [
    for (final m in recovery)
      if (routineMuscles.contains(m.muscleGroup) && hasRecoveryEstimate(m)) m,
  ];
  if (estimated.isEmpty) return base;

  final notReady =
      [
        for (final m in estimated)
          if (recoveryTierFor(m) != RecoveryTier.ready) m,
      ]..sort((a, b) {
        final byPct = a.recoveryPct.compareTo(b.recoveryPct);
        if (byPct != 0) return byPct;
        return _muscleOrder(
          a.muscleGroup,
        ).compareTo(_muscleOrder(b.muscleGroup));
      });

  if (notReady.isEmpty) return '$base, all muscles ready';
  final worst = notReady.first;
  return '$base, ${worst.muscleGroup.label.toLowerCase()} is '
      '${worst.recoveryPct.round()}% recovered';
}

String? formatNextMealSubtitle(DailySummary summary) {
  final budget = computeDailyCalorieBudget(summary);
  if (budget == null) return null;

  final kcalAmount = '${formatCommaInt(budget.diff)} kcal';
  final proTarget = summary.targets?.dailyProteinTargetG;
  if (proTarget == null) {
    return budget.isOver ? '$kcalAmount over' : '$kcalAmount left';
  }

  final consumedPro = summary.consumed.proteinG;
  final proOver = consumedPro > proTarget;
  final proDiff = proOver ? consumedPro - proTarget : proTarget - consumedPro;
  final proAmount = '${formatMacroGrams(proDiff)} g protein';

  if (!budget.isOver && !proOver) {
    return '$kcalAmount and $proAmount left';
  }
  if (budget.isOver && proOver) {
    return '$kcalAmount and $proAmount over';
  }
  if (budget.isOver) {
    return '$kcalAmount over, $proAmount left';
  }
  return '$kcalAmount left, $proAmount over';
}

class TodayWeighInNextData {
  final String title;
  final String? subtitle;

  const TodayWeighInNextData({required this.title, this.subtitle});
}

TodayWeighInNextData? buildTodayWeighInNext({
  required DateTime today,
  required List<WeightLogEntry> history,
  required WeightLogEntry? latest,
}) {
  final t = stripTime(today);
  for (final entry in history) {
    if (stripTime(entry.date) == t) return null;
  }
  if (latest != null && stripTime(latest.date) == t) return null;

  WeightLogEntry? lastBefore;
  for (final entry in history) {
    if (lastBefore == null ||
        stripTime(entry.date).isAfter(stripTime(lastBefore.date))) {
      lastBefore = entry;
    }
  }
  if (lastBefore == null ||
      (latest != null &&
          stripTime(latest.date).isAfter(stripTime(lastBefore.date)))) {
    lastBefore = latest;
  }

  if (lastBefore == null) {
    return const TodayWeighInNextData(title: 'Weigh in');
  }
  return TodayWeighInNextData(
    title: 'Weigh in',
    subtitle:
        'Last: ${formatWeightKg(lastBefore.weightKg)} '
        '${formatWeighInRelativeDay(lastBefore.date, t)}',
  );
}

enum TodayWorkoutNextKind { resume, start, buildRoutine }

class TodayWorkoutNextData {
  final TodayWorkoutNextKind kind;
  final String title;
  final String? subtitle;
  final String buttonLabel;
  final Routine? routine;
  final WorkoutSession? activeSession;

  const TodayWorkoutNextData({
    required this.kind,
    required this.title,
    this.subtitle,
    required this.buttonLabel,
    this.routine,
    this.activeSession,
  });
}

TodayWorkoutNextData? buildTodayWorkoutNext({
  required DateTime today,
  required List<Routine> routines,
  required List<WorkoutSession> history,
  required WorkoutSession? activeSession,
  required List<MuscleRecovery>? recovery,
}) {
  if (activeSession != null) {
    Routine? match;
    for (final r in routines) {
      if (r.id == activeSession.routineId) {
        match = r;
        break;
      }
    }
    final title =
        match?.name ?? activeSession.routineName ?? 'Workout in progress';
    final setsCount = countMainSets(activeSession.sets);
    final subtitle = setsCount > 0
        ? '${pluralize(setsCount, 'set')} logged'
        : 'In progress';
    return TodayWorkoutNextData(
      kind: TodayWorkoutNextKind.resume,
      title: title,
      subtitle: subtitle,
      buttonLabel: 'Resume',
      routine: match,
      activeSession: activeSession,
    );
  }

  final todayWire = formatWireDate(stripTime(today));
  final finishedToday = history.any(
    (s) => s.status == 'completed' && s.localDate == todayWire,
  );
  if (finishedToday) return null;

  final next = pickNextRoutine(routines, history);
  if (next == null) {
    return const TodayWorkoutNextData(
      kind: TodayWorkoutNextKind.buildRoutine,
      title: 'Build a routine',
      subtitle: 'Add exercises to start tracking your workouts',
      buttonLabel: 'Build',
    );
  }

  return TodayWorkoutNextData(
    kind: TodayWorkoutNextKind.start,
    title: next.name,
    subtitle: formatWorkoutRecoveryHint(routine: next, recovery: recovery),
    buttonLabel: 'Start',
    routine: next,
  );
}

class TodayStepsNextData {
  final String title;
  final String? subtitle;
  final double? progress;
  final int? loggedSteps;

  const TodayStepsNextData({
    required this.title,
    this.subtitle,
    this.progress,
    this.loggedSteps,
  });
}

TodayStepsNextData buildTodayStepsNext({
  required DateTime today,
  required List<StepDay> steps,
  required int? stepGoal,
}) {
  final logged = stepsForDay(steps, stripTime(today));
  if (logged == null) {
    return TodayStepsNextData(
      title: 'Steps',
      subtitle: stepGoal != null ? 'Goal ${formatCommaInt(stepGoal)}' : null,
    );
  }

  final title = '${formatCommaInt(logged)} ${logged == 1 ? 'step' : 'steps'}';
  if (stepGoal == null || stepGoal <= 0) {
    return TodayStepsNextData(title: title, loggedSteps: logged);
  }
  if (logged >= stepGoal) {
    return TodayStepsNextData(
      title: title,
      subtitle: 'Goal of ${formatCommaInt(stepGoal)} reached',
      progress: 1.0,
      loggedSteps: logged,
    );
  }
  return TodayStepsNextData(
    title: title,
    subtitle:
        '${formatCommaInt(stepGoal - logged)} to your goal of '
        '${formatCommaInt(stepGoal)}',
    progress: (logged / stepGoal).clamp(0.0, 1.0),
    loggedSteps: logged,
  );
}

enum TodayLoggedItemKind { weighIn, meal, workout, cardio }

class TodayLoggedItem {
  final String id;
  final TodayLoggedItemKind kind;
  final DateTime? time;
  final String title;
  final String? subtitle;
  final bool isEstimate;
  final String actionHint;
  final Meal? meal;
  final WorkoutSession? workout;
  final CardioSession? cardio;
  final WeightLogEntry? weight;

  const TodayLoggedItem({
    required this.id,
    required this.kind,
    required this.time,
    required this.title,
    this.subtitle,
    this.isEstimate = false,
    required this.actionHint,
    this.meal,
    this.workout,
    this.cardio,
    this.weight,
  });
}

String? _formatWeighInTrendSubtitle({
  required DateTime selectedDay,
  required DateTime today,
  required WeightTrend? weightTrend,
}) {
  if (weightTrend == null) return null;
  final d = stripTime(selectedDay);
  final t = stripTime(today);

  if (d == t) {
    final trendKg = weightTrend.trendKg;
    if (trendKg == null) return null;
    final trendText = 'Trend ${roundWeightKg(trendKg).toStringAsFixed(1)}';
    final rate = weightTrend.weeklyRateKg;
    if (rate == null) return trendText;
    if (rate.abs() < 0.05) return '$trendText, holding steady';
    final mag = rate.abs().toStringAsFixed(1);
    if (rate < 0) return '$trendText, down $mag kg a week';
    return '$trendText, up $mag kg a week';
  }

  for (final pt in weightTrend.points) {
    if (stripTime(pt.date) == d) {
      return 'Trend ${roundWeightKg(pt.trendKg).toStringAsFixed(1)}';
    }
  }
  return null;
}

List<TodayLoggedItem> buildTodayLoggedItems({
  required DateTime selectedDay,
  required DateTime today,
  required List<WeightLogEntry>? weightHistory,
  required WeightTrend? weightTrend,
  required List<Meal>? meals,
  required List<WorkoutSession>? workouts,
  required Map<String, WorkoutDetail> workoutDetails,
  required List<CardioSession>? cardioSessions,
}) {
  final day = stripTime(selectedDay);
  final wireDay = formatWireDate(day);
  final items = <TodayLoggedItem>[];

  if (weightHistory != null) {
    for (final entry in weightHistory) {
      if (stripTime(entry.date) != day) continue;
      items.add(
        TodayLoggedItem(
          id: 'weight-${entry.id}',
          kind: TodayLoggedItemKind.weighIn,
          time: entry.createdAt.toLocal(),
          title: formatWeightKg(entry.weightKg),
          subtitle: _formatWeighInTrendSubtitle(
            selectedDay: day,
            today: today,
            weightTrend: weightTrend,
          ),
          actionHint: 'Edit weigh-in',
          weight: entry,
        ),
      );
    }
  }

  if (meals != null) {
    for (final meal in meals) {
      if (meal.date != wireDay) continue;
      final typeLabel = meal.mealType?.formLabel ?? 'Meal';
      final title = '$typeLabel, ${formatCommaInt(meal.calories)} kcal';
      final parts = <String>[
        if (meal.name.trim().isNotEmpty) meal.name.trim(),
        if (meal.proteinG != null)
          '${formatMacroGrams(meal.proteinG!)} g protein',
      ];
      items.add(
        TodayLoggedItem(
          id: 'meal-${meal.id}',
          kind: TodayLoggedItemKind.meal,
          time: (meal.loggedAt ?? meal.createdAt).toLocal(),
          title: title,
          subtitle: parts.isEmpty ? null : parts.join(', '),
          isEstimate: meal.source?.isEstimate == true,
          actionHint: 'Edit meal',
          meal: meal,
        ),
      );
    }
  }

  if (workouts != null) {
    for (final session in workouts) {
      if (session.status != 'completed' || session.localDate != wireDay) {
        continue;
      }
      final detail = workoutDetails[session.id];
      final title = (detail?.routineName ?? session.routineName)?.trim();
      final duration = detail?.durationMinutes ?? session.durationMinutes;
      final setsCount = detail == null ? null : countMainSets(detail.sets);
      final effort = detail?.effort;

      final parts = <String>[
        if (setsCount != null && setsCount > 0) pluralize(setsCount, 'set'),
        if (duration != null) '$duration min',
        if (effort != null) 'effort $effort',
      ];
      items.add(
        TodayLoggedItem(
          id: 'workout-${session.id}',
          kind: TodayLoggedItemKind.workout,
          time: session.startTime.toLocal(),
          title: (title == null || title.isEmpty) ? 'Workout' : title,
          subtitle: parts.isEmpty ? null : parts.join(', '),
          actionHint: 'View workout',
          workout: session,
        ),
      );
    }
  }

  if (cardioSessions != null) {
    for (final session in cardioSessions) {
      if (session.date != wireDay) continue;
      final createdLocal = session.createdAt.toLocal();
      final sameDay = formatWireDate(stripTime(createdLocal)) == session.date;
      final typeLabel = session.activityType?.label ?? 'Other';
      final title = '$typeLabel, ${session.durationMinutes} min';
      final parts = <String>[
        if (session.intensity != null) session.intensity!.label,
        if (session.distanceKm != null)
          '${formatDistanceKm(session.distanceKm!)} km',
        if (session.caloriesBurned != null)
          '${formatCommaInt(session.caloriesBurned!)} kcal',
      ];
      items.add(
        TodayLoggedItem(
          id: 'cardio-${session.id}',
          kind: TodayLoggedItemKind.cardio,
          time: sameDay ? createdLocal : null,
          title: title,
          subtitle: parts.isEmpty ? null : parts.join(', '),
          actionHint: 'Open Cardio',
          cardio: session,
        ),
      );
    }
  }

  items.sort((a, b) {
    if (a.time == null && b.time == null) {
      final byKind = a.kind.index.compareTo(b.kind.index);
      if (byKind != 0) return byKind;
      return a.id.compareTo(b.id);
    }
    if (a.time == null) return 1;
    if (b.time == null) return -1;
    final byTime = a.time!.compareTo(b.time!);
    if (byTime != 0) return byTime;
    final byKind = a.kind.index.compareTo(b.kind.index);
    if (byKind != 0) return byKind;
    return a.id.compareTo(b.id);
  });

  return items;
}

String formatLogSheetTitle(DateTime selectedDay, DateTime today) {
  final d = stripTime(selectedDay);
  final t = stripTime(today);
  if (d == t) return 'Log';
  if (d == stepCalendarDay(t, -1)) return 'Log for yesterday';
  return 'Log for ${formatShortWeekdayDayMonth(d)}';
}

String formatLogSheetWeightSubtitle({
  required DateTime today,
  required bool isLoading,
  required bool hasError,
  required List<WeightLogEntry>? history,
  required WeightLogEntry? latest,
}) {
  if (isLoading || hasError) return 'Log a weigh-in';
  WeightLogEntry? last;
  if (history != null) {
    for (final entry in history) {
      if (last == null || stripTime(entry.date).isAfter(stripTime(last.date))) {
        last = entry;
      }
    }
  }
  if (last == null ||
      (latest != null &&
          stripTime(latest.date).isAfter(stripTime(last.date)))) {
    last = latest;
  }
  if (last == null) return 'No weigh-in yet';
  return 'Last: ${formatWeightKg(last.weightKg)} '
      '${formatWeighInRelativeDay(last.date, stripTime(today))}';
}

String formatLogSheetStepsSubtitle({
  required bool isToday,
  required DateTime selectedDay,
  required bool isLoading,
  required bool hasError,
  required List<StepDay>? steps,
}) {
  if (isLoading || hasError || steps == null) return 'Log steps';
  final logged = stepsForDay(steps, stripTime(selectedDay));
  if (logged == null) return 'Not logged yet';
  final formatted = formatCommaInt(logged);
  return isToday ? '$formatted so far today' : '$formatted that day';
}

String? formatLogSheetWorkoutSubtitle(TodayWorkoutNextData? data) {
  if (data == null) return null;
  return switch (data.kind) {
    TodayWorkoutNextKind.resume => 'Resume ${data.title}',
    TodayWorkoutNextKind.start => 'Next: ${data.title}',
    TodayWorkoutNextKind.buildRoutine => 'Build a routine',
  };
}

class TodayLogSheetWorkoutState {
  final String subtitle;
  final TodayWorkoutNextData? actionData;
  final bool openWorkoutsTab;

  const TodayLogSheetWorkoutState({
    required this.subtitle,
    this.actionData,
    this.openWorkoutsTab = false,
  });
}

/// Resolves the Workout row on today's `+` sheet. Unlike Next on Today, this
/// row is always shown: completed workouts offer the next routine, in-progress
/// workouts offer Resume even if routines or history failed, and loading or
/// error states with nothing in progress open the Workouts tab.
TodayLogSheetWorkoutState buildLogSheetWorkoutState({
  required List<Routine>? routines,
  required List<WorkoutSession>? history,
  required WorkoutSession? activeSession,
  required bool isActiveLoading,
  required bool hasActiveError,
  required bool hasRoutinesError,
  required bool hasHistoryError,
}) {
  if (activeSession != null && !hasActiveError) {
    final data = buildTodayWorkoutNext(
      today: DateTime(2000),
      routines: routines ?? const [],
      history: history ?? const [],
      activeSession: activeSession,
      recovery: null,
    )!;
    return TodayLogSheetWorkoutState(
      subtitle: formatLogSheetWorkoutSubtitle(data)!,
      actionData: data,
    );
  }

  if (isActiveLoading ||
      hasActiveError ||
      routines == null ||
      hasRoutinesError ||
      history == null ||
      hasHistoryError) {
    return const TodayLogSheetWorkoutState(
      subtitle: 'Start a workout',
      openWorkoutsTab: true,
    );
  }

  final next = pickNextRoutine(routines, history);
  if (next == null) {
    const data = TodayWorkoutNextData(
      kind: TodayWorkoutNextKind.buildRoutine,
      title: 'Build a routine',
      subtitle: 'Add exercises to start tracking your workouts',
      buttonLabel: 'Build',
    );
    return TodayLogSheetWorkoutState(
      subtitle: formatLogSheetWorkoutSubtitle(data)!,
      actionData: data,
    );
  }

  final data = TodayWorkoutNextData(
    kind: TodayWorkoutNextKind.start,
    title: next.name,
    subtitle: formatWorkoutRecoveryHint(routine: next, recovery: null),
    buttonLabel: 'Start',
    routine: next,
  );
  return TodayLogSheetWorkoutState(
    subtitle: formatLogSheetWorkoutSubtitle(data)!,
    actionData: data,
  );
}
