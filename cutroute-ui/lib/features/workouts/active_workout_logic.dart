import 'dart:math' as math;

import '../../core/utils/pluralize.dart';
import '../../core/widgets/metric_charts.dart';
import '../lifts/lift_logic.dart';
import '../lifts/lift_models.dart';
import '../routines/superset_logic.dart';
import 'active_workout_controller.dart';
import 'dropset_logic.dart';
import 'workout_models.dart';

double _round2(double value) => (value * 100).roundToDouble() / 100;

/// Estimated one-rep max matching the server's Epley formula:
/// `weight * (1 + reps / 30)`, returning `weight` itself for 1 rep.
/// Returns `0.0` when [weightKg] <= 0 or [reps] <= 0.
double estimate1rm(double weightKg, int reps) {
  if (weightKg <= 0 || reps <= 0) return 0.0;
  if (reps == 1) return _round2(weightKg);
  return _round2(weightKg * (1.0 + reps / 30.0));
}

/// Formats rest timer seconds as `M:SS` (e.g. `42` -> `"0:42"`, `60` -> `"1:00"`).
String formatRestTime(int totalSeconds) {
  final safe = totalSeconds < 0 ? 0 : totalSeconds;
  final minutes = safe ~/ 60;
  final seconds = safe % 60;
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

/// Formats a set for display: `"80 × 8"`, `"82.5 × 7"`, or `"8 reps"` at 0 kg.
String formatSetDisplay(double weightKg, int reps) {
  if (weightKg == 0) {
    return pluralize(reps, 'rep');
  }
  return '${formatWeight(weightKg)} × $reps';
}

/// Formats a set for screen readers.
String formatSetSpoken(double weightKg, int reps) {
  if (weightKg == 0) {
    return pluralize(reps, 'rep');
  }
  return '${formatWeight(weightKg)} kilograms times $reps';
}

List<LiftHistoryPoint> _priorCompletedHistory(
  List<LiftHistoryPoint>? history,
  String? currentSessionId,
) {
  if (history == null) return const [];
  if (currentSessionId == null) return history;
  return [
    for (final p in history)
      if (p.sessionId != currentSessionId) p,
  ];
}

/// Returns a flag per set in [todaySets] indicating whether its estimated 1RM
/// strictly beats every set from earlier completed sessions and every earlier
/// set today. Never marks on the first time doing an exercise, never for 0 kg
/// or 0 reps, and never while [history] is null (loading or failed).
List<bool> computeTodayBestFlags({
  required List<LoggedSet> todaySets,
  required List<LiftHistoryPoint>? history,
  String? currentSessionId,
}) {
  if (todaySets.isEmpty) return const [];
  final prior = _priorCompletedHistory(history, currentSessionId);
  if (prior.isEmpty) {
    return List<bool>.filled(todaySets.length, false);
  }

  var bestSoFar = 0.0;
  for (final p in prior) {
    if (p.sets.isEmpty) {
      if (p.est1rmKg > bestSoFar) bestSoFar = p.est1rmKg;
    } else {
      for (final s in p.sets) {
        final e = estimate1rm(s.weightKg, s.reps);
        if (e > bestSoFar) bestSoFar = e;
      }
    }
  }

  final flags = <bool>[];
  for (final s in todaySets) {
    if (s.weightKg <= 0 || s.reps <= 0) {
      flags.add(false);
      continue;
    }
    final e = estimate1rm(s.weightKg, s.reps);
    if (e > bestSoFar) {
      flags.add(true);
      bestSoFar = e;
    } else {
      flags.add(false);
    }
  }
  return flags;
}

class SetTableRowData {
  final int setNumber;
  final String lastTimeLabel;
  final String lastTimeSpoken;
  final String todayLabel;
  final String todaySpoken;
  final bool isDone;
  final bool isCurrent;
  final bool isBest;
  final LoggedSet? loggedSet;

  const SetTableRowData({
    required this.setNumber,
    required this.lastTimeLabel,
    required this.lastTimeSpoken,
    required this.todayLabel,
    required this.todaySpoken,
    required this.isDone,
    required this.isCurrent,
    required this.isBest,
    this.loggedSet,
  });

  String get semanticLabel {
    final parts = <String>['Set $setNumber', 'last time $lastTimeSpoken'];
    if (isDone) {
      parts.add('today $todaySpoken');
      if (isBest) parts.add('Best');
      parts.add('done');
    } else if (isCurrent) {
      parts.add('current set');
    }
    return parts.join(', ');
  }
}

List<SetTableRowData> buildSetTableRows({
  required ExerciseProgress progress,
  required int currentSet,
  required List<LiftHistoryPoint>? history,
  String? currentSessionId,
}) {
  final mainLogged = mainSetsOnly(progress.logged);
  final rowCount = math.max(progress.exercise.targetSets, mainLogged.length);
  final prevBySet = <int, PreviousSetItem>{
    for (final s in mainSetsOnly(
      progress.previous?.sets ?? const <PreviousSetItem>[],
    ))
      s.setNumber: s,
  };
  final bestFlags = computeTodayBestFlags(
    todaySets: mainLogged,
    history: history,
    currentSessionId: currentSessionId,
  );

  final loggedBySet = <int, (LoggedSet, bool)>{};
  for (var i = 0; i < mainLogged.length; i++) {
    final s = mainLogged[i];
    loggedBySet[s.setNumber] = (s, bestFlags[i]);
  }

  final rows = <SetTableRowData>[];
  for (var setNumber = 1; setNumber <= rowCount; setNumber++) {
    final prev = prevBySet[setNumber];
    final lastTimeLabel = prev == null
        ? 'None'
        : formatSetDisplay(prev.weightKg, prev.reps);
    final lastTimeSpoken = prev == null
        ? 'none'
        : formatSetSpoken(prev.weightKg, prev.reps);

    final matched = loggedBySet[setNumber];
    final indexFallback = matched == null && setNumber - 1 < mainLogged.length
        ? (mainLogged[setNumber - 1], bestFlags[setNumber - 1])
        : null;
    final doneEntry = matched ?? indexFallback;
    final isDone = doneEntry != null;
    final isCurrent = !isDone && setNumber == currentSet;

    rows.add(
      SetTableRowData(
        setNumber: setNumber,
        lastTimeLabel: lastTimeLabel,
        lastTimeSpoken: lastTimeSpoken,
        todayLabel: isDone
            ? formatSetDisplay(doneEntry.$1.weightKg, doneEntry.$1.reps)
            : (isCurrent ? 'Now' : ''),
        todaySpoken: isDone
            ? formatSetSpoken(doneEntry.$1.weightKg, doneEntry.$1.reps)
            : (isCurrent ? 'now' : ''),
        isDone: isDone,
        isCurrent: isCurrent,
        isBest: isDone && doneEntry.$2,
        loggedSet: doneEntry?.$1,
      ),
    );
  }
  return rows;
}

class ExerciseVolumeSummary {
  final bool isBodyweight;
  final double todayValue;
  final double lastTimeValue;
  final List<MetricChartPoint> bars;
  final String firstDateLabel;
  final String semanticLabel;

  const ExerciseVolumeSummary({
    required this.isBodyweight,
    required this.todayValue,
    required this.lastTimeValue,
    required this.bars,
    required this.firstDateLabel,
    required this.semanticLabel,
  });

  String get todayNumberText => isBodyweight
      ? pluralize(todayValue.round(), 'rep')
      : '${formatVolume(todayValue)} kg';

  String get lastTimeText => isBodyweight
      ? '${pluralize(lastTimeValue.round(), 'rep')} last time'
      : '${formatVolume(lastTimeValue)} kg last time';
}

ExerciseVolumeSummary? buildVolumeSummary({
  required String exerciseName,
  required List<LoggedSet> todaySets,
  required List<LiftHistoryPoint>? history,
  required DateTime today,
  String? currentSessionId,
}) {
  final prior = _priorCompletedHistory(history, currentSessionId);
  if (prior.isEmpty) return null;

  final recent = prior.length > 8 ? prior.sublist(prior.length - 8) : prior;

  var allZeroWeight = true;
  for (final p in recent) {
    if (p.sets.isEmpty) {
      if (p.topWeightKg != 0) allZeroWeight = false;
    } else {
      for (final s in p.sets) {
        if (s.weightKg != 0) allZeroWeight = false;
      }
    }
  }
  for (final s in todaySets) {
    if (s.weightKg != 0) allZeroWeight = false;
  }

  final double todayValue = allZeroWeight
      ? todaySets.fold<double>(0, (sum, s) => sum + s.reps)
      : _round2(
          todaySets.fold<double>(0, (sum, s) => sum + s.weightKg * s.reps),
        );
  final last = recent.last;
  final double lastTimeValue = allZeroWeight
      ? sessionTotalReps(last.sets).toDouble()
      : last.volumeKg;

  final bars = <MetricChartPoint>[
    for (final p in recent)
      MetricChartPoint(
        date: p.localDate,
        value: allZeroWeight ? sessionTotalReps(p.sets).toDouble() : p.volumeKg,
      ),
    MetricChartPoint(date: today, value: todayValue),
  ];

  final firstDateLabel = formatMetricChartDate(bars.first.date);
  final todayWords = allZeroWeight
      ? pluralize(todayValue.round(), 'rep')
      : '${formatVolume(todayValue)} kg';
  final lastWords = allZeroWeight
      ? pluralize(lastTimeValue.round(), 'rep')
      : '${formatVolume(lastTimeValue)} kg';
  final sessionCount = recent.length;
  final sessionsWord = pluralize(sessionCount, 'earlier session');
  final metricWord = allZeroWeight ? 'total reps' : 'volume';

  return ExerciseVolumeSummary(
    isBodyweight: allZeroWeight,
    todayValue: todayValue,
    lastTimeValue: lastTimeValue,
    bars: bars,
    firstDateLabel: firstDateLabel,
    semanticLabel:
        '$exerciseName $metricWord, $todayWords so far today, '
        '$lastWords last time, across $sessionsWord and today.',
  );
}

bool shouldShowVolumeBlock({
  required double screenHeight,
  required double textScale,
  required ExerciseVolumeSummary? summary,
}) {
  return summary != null && screenHeight >= 700 && textScale <= 1.15;
}

/// Snapshot of one exercise slot for superset progression decisions.
class SupersetStepExercise {
  final int? supersetGroup;
  final int targetSets;
  final int mainSetsDone;

  const SupersetStepExercise({
    required this.supersetGroup,
    required this.targetSets,
    required this.mainSetsDone,
  });

  bool get isOpen => mainSetsDone < targetSets;
}

/// Target exercise index and whether to run the rest timer after logging a set.
class NextExerciseResult {
  final int index;
  final bool shouldRest;

  const NextExerciseResult({required this.index, required this.shouldRest});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NextExerciseResult &&
          index == other.index &&
          shouldRest == other.shouldRest;

  @override
  int get hashCode => Object.hash(index, shouldRest);

  @override
  String toString() =>
      'NextExerciseResult(index: $index, shouldRest: $shouldRest)';
}

/// When landing on [index] from a previous exercise or resume, redirects to
/// the open member of its superset with the fewest main sets (first in order
/// when equal). Returns [index] itself when not in a superset or none is open.
int landingExerciseIndex(List<SupersetStepExercise> exercises, int index) {
  if (exercises.isEmpty) return 0;
  final safeIndex = index.clamp(0, exercises.length - 1);
  final groups = normalizeSupersetGroups([
    for (final e in exercises) e.supersetGroup,
  ]);
  final members = supersetMemberIndices(groups, safeIndex);
  if (members.isEmpty) return safeIndex;

  int? best;
  for (final m in members) {
    if (!exercises[m].isOpen) continue;
    if (best == null ||
        exercises[m].mainSetsDone < exercises[best].mainSetsDone) {
      best = m;
    }
  }
  return best ?? safeIndex;
}

/// Picks the exercise to show on resume: the first open exercise, with
/// superset landing applied. Returns `0` when all exercises are finished.
int resumeExerciseIndex(List<SupersetStepExercise> exercises) {
  final firstOpen = exercises.indexWhere((e) => e.isOpen);
  if (firstOpen == -1) return 0;
  return landingExerciseIndex(exercises, firstOpen);
}

/// Determines which exercise to go to and whether to rest after a main set was
/// logged at [loggedIndex]. [exercises] must reflect main set counts **after**
/// the set was added.
NextExerciseResult nextExerciseAfterSet({
  required List<SupersetStepExercise> exercises,
  required int loggedIndex,
}) {
  final groups = normalizeSupersetGroups([
    for (final e in exercises) e.supersetGroup,
  ]);
  final members = supersetMemberIndices(groups, loggedIndex);

  if (members.isEmpty) {
    final logged = exercises[loggedIndex];
    if (logged.mainSetsDone >= logged.targetSets &&
        loggedIndex < exercises.length - 1) {
      return NextExerciseResult(
        index: landingExerciseIndex(exercises, loggedIndex + 1),
        shouldRest: true,
      );
    }
    return NextExerciseResult(index: loggedIndex, shouldRest: true);
  }

  final loggedCount = exercises[loggedIndex].mainSetsDone;
  final openMembers = [
    for (final m in members)
      if (exercises[m].isOpen) m,
  ];

  // No open member left: rest and advance past the superset (with landing).
  if (openMembers.isEmpty) {
    final afterLast = members.last + 1;
    if (afterLast < exercises.length) {
      return NextExerciseResult(
        index: landingExerciseIndex(exercises, afterLast),
        shouldRest: true,
      );
    }
    return NextExerciseResult(index: loggedIndex, shouldRest: true);
  }

  // Round not finished: another open member has fewer main sets than count(k).
  int? behindOther;
  for (final m in openMembers) {
    if (m == loggedIndex) continue;
    final count = exercises[m].mainSetsDone;
    if (count < loggedCount) {
      if (behindOther == null || count < exercises[behindOther].mainSetsDone) {
        behindOther = m;
      }
    }
  }
  if (behindOther != null) {
    return NextExerciseResult(index: behindOther, shouldRest: false);
  }

  // Round finished: rest and go to open member with fewest main sets.
  var bestOpen = openMembers.first;
  for (final m in openMembers.skip(1)) {
    if (exercises[m].mainSetsDone < exercises[bestOpen].mainSetsDone) {
      bestOpen = m;
    }
  }
  return NextExerciseResult(index: bestOpen, shouldRest: true);
}
