import '../../core/utils/date_formatting.dart';
import '../lifts/lift_logic.dart';
import '../lifts/lift_models.dart';
import 'workout_models.dart';

class WorkoutExerciseGroup {
  final String exerciseId;
  final String exerciseName;
  final List<WorkoutDetailSet> sets;
  final bool isBodyweight;
  final bool isRecord;
  final double totalVolumeKg;
  final int totalReps;
  final String setsLabel;

  const WorkoutExerciseGroup({
    required this.exerciseId,
    required this.exerciseName,
    required this.sets,
    required this.isBodyweight,
    required this.isRecord,
    required this.totalVolumeKg,
    required this.totalReps,
    required this.setsLabel,
  });
}

class WorkoutDetailSummary {
  final bool hasSets;
  final bool isAllBodyweight;
  final double totalVolumeKg;
  final int totalReps;
  final int setCount;
  final int? durationMinutes;
  final bool hasFeedback;
  final int? effort;
  final String? effortCaption;
  final List<WorkoutExerciseGroup> exercises;

  const WorkoutDetailSummary({
    required this.hasSets,
    required this.isAllBodyweight,
    required this.totalVolumeKg,
    required this.totalReps,
    required this.setCount,
    required this.durationMinutes,
    required this.hasFeedback,
    required this.effort,
    required this.effortCaption,
    required this.exercises,
  });
}

WorkoutDetailSummary summarizeWorkoutDetail(WorkoutDetail detail) {
  final hasFeedback = detail.effort != null;
  final labelLower = detail.effortLabel?.trim().toLowerCase();
  final effortCaption = !hasFeedback
      ? null
      : (labelLower != null && labelLower.isNotEmpty
            ? 'effort, $labelLower'
            : 'effort');

  if (detail.sets.isEmpty) {
    return WorkoutDetailSummary(
      hasSets: false,
      isAllBodyweight: false,
      totalVolumeKg: 0,
      totalReps: 0,
      setCount: 0,
      durationMinutes: detail.durationMinutes,
      hasFeedback: hasFeedback,
      effort: detail.effort,
      effortCaption: effortCaption,
      exercises: const [],
    );
  }

  final recordIds = detail.recordExerciseIds.toSet();
  final order = <String>[];
  final grouped = <String, List<WorkoutDetailSet>>{};
  for (final s in detail.sets) {
    if (!grouped.containsKey(s.exerciseId)) {
      order.add(s.exerciseId);
      grouped[s.exerciseId] = [];
    }
    grouped[s.exerciseId]!.add(s);
  }

  var totalVolume = 0.0;
  var totalReps = 0;
  var allBodyweight = true;
  final exercises = <WorkoutExerciseGroup>[];

  for (final exId in order) {
    final sets = grouped[exId]!;
    final exName = sets.first.exerciseName;
    var exVolume = 0.0;
    var exReps = 0;
    var exBodyweight = true;
    for (final s in sets) {
      exReps += s.reps;
      exVolume += s.reps * s.weightKg;
      if (s.weightKg != 0) {
        exBodyweight = false;
        allBodyweight = false;
      }
    }
    totalVolume += exVolume;
    totalReps += exReps;

    final liftSets = [
      for (final s in sets)
        LiftSet(setNumber: s.setNumber, reps: s.reps, weightKg: s.weightKg),
    ];

    exercises.add(
      WorkoutExerciseGroup(
        exerciseId: exId,
        exerciseName: exName,
        sets: sets,
        isBodyweight: exBodyweight,
        isRecord: recordIds.contains(exId),
        totalVolumeKg: exVolume,
        totalReps: exReps,
        setsLabel: formatSetGroups(liftSets, isBodyweight: exBodyweight),
      ),
    );
  }

  return WorkoutDetailSummary(
    hasSets: true,
    isAllBodyweight: allBodyweight,
    totalVolumeKg: totalVolume,
    totalReps: totalReps,
    setCount: detail.sets.length,
    durationMinutes: detail.durationMinutes,
    hasFeedback: hasFeedback,
    effort: detail.effort,
    effortCaption: effortCaption,
    exercises: exercises,
  );
}

String formatClockTime(DateTime localDateTime) {
  final h = localDateTime.hour.toString().padLeft(2, '0');
  final m = localDateTime.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

/// Formats e.g. `"Tuesday 15 December, 17:40 to 18:42"` in local time.
/// Adds the year when [startTime] is not in [today]'s year, and omits the end
/// time when [endTime] is null.
String formatWorkoutDateLine(
  DateTime startTime,
  DateTime? endTime,
  DateTime today,
) {
  final startLocal = startTime.toLocal();
  final endLocal = endTime?.toLocal();
  final dayBase = formatFullDayName(startLocal);
  final dayText = startLocal.year == today.year
      ? dayBase
      : '$dayBase ${startLocal.year}';
  final startClock = formatClockTime(startLocal);
  if (endLocal == null) {
    return '$dayText, $startClock';
  }
  return '$dayText, $startClock to ${formatClockTime(endLocal)}';
}

/// Returns completed sessions for [day], sorted oldest first (newest last).
List<WorkoutSession> completedSessionsForDay(
  List<WorkoutSession> history,
  DateTime day,
) {
  final wireDay = formatWireDate(stripTime(day));
  final matches = [
    for (final s in history)
      if (s.status == 'completed' && s.localDate == wireDay) s,
  ];
  matches.sort((a, b) => a.startTime.compareTo(b.startTime));
  return matches;
}
