import '../../core/models/muscle_group.dart';
import '../../core/utils/date_formatting.dart';
import '../../core/utils/pluralize.dart';
import '../routines/routine_models.dart';
import '../workouts/workout_models.dart';

enum RecoveryTier { resting, almost, ready, noEstimate }

/// Single source of truth for recovery cut-offs:
/// under 40 = resting, 40 to 80 = almost, over 80 = ready.
const double kRecoveryRestingBelow = 40.0;
const double kRecoveryReadyAbove = 80.0;

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const _months = [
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

bool hasRecoveryEstimate(MuscleRecovery m) => m.lastTrainedAt != null;

RecoveryTier recoveryTierFor(MuscleRecovery m) {
  if (!hasRecoveryEstimate(m)) return RecoveryTier.noEstimate;
  if (m.recoveryPct < kRecoveryRestingBelow) return RecoveryTier.resting;
  if (m.recoveryPct <= kRecoveryReadyAbove) return RecoveryTier.almost;
  return RecoveryTier.ready;
}

/// Back, lats, traps and rear delts count as one area for recommendations.
String recoveryAreaKey(MuscleGroup group) {
  switch (group) {
    case MuscleGroup.back:
    case MuscleGroup.lats:
    case MuscleGroup.traps:
    case MuscleGroup.rearDelts:
      return 'back';
    default:
      return group.key;
  }
}

int _calendarDaysBetween(DateTime fromDay, DateTime toDay) {
  final a = DateTime.utc(fromDay.year, fromDay.month, fromDay.day);
  final b = DateTime.utc(toDay.year, toDay.month, toDay.day);
  return b.difference(a).inDays;
}

String formatTrainedDay(DateTime lastTrainedAt, DateTime now) {
  final lastLocal = stripTime(lastTrainedAt.toLocal());
  final today = stripTime(now.toLocal());
  final days = _calendarDaysBetween(lastLocal, today);
  if (days <= 0) return 'Trained today';
  if (days == 1) return 'Trained yesterday';
  return 'Trained $days days ago';
}

/// Moment the muscle passes 80% (`last_trained_at` + 0.8 * effective hours),
/// rendered in days (never hours) on the user's local clock.
String formatReadyDay(MuscleRecovery m, DateTime now) {
  if (!hasRecoveryEstimate(m)) return '';
  if (recoveryTierFor(m) == RecoveryTier.ready) return 'Ready now';

  final nowLocal = now.toLocal();
  final today = stripTime(nowLocal);
  final readyMs = (0.8 * m.effectiveRecoveryHours * 3600 * 1000).round();
  final readyAt = m.lastTrainedAt!.toLocal().add(
    Duration(milliseconds: readyMs),
  );
  final readyDay = stripTime(readyAt);

  if (!readyAt.isAfter(nowLocal) || readyDay.isBefore(today)) {
    return 'Ready today';
  }
  final daysAway = _calendarDaysBetween(today, readyDay);
  if (daysAway == 0) {
    return readyAt.hour >= 17 ? 'Ready tonight' : 'Ready today';
  }
  if (daysAway == 1) return 'Ready tomorrow';
  final weekday = _weekdays[readyDay.weekday - 1];
  if (daysAway <= 6) return 'Ready $weekday';
  final month = _months[readyDay.month - 1];
  return 'Ready $weekday ${readyDay.day} $month';
}

int _muscleOrder(MuscleGroup g) => MuscleGroup.values.indexOf(g);

class RecoveryLeadAdvice {
  final String title;
  final String? restLine;
  final String? conflictLine;

  const RecoveryLeadAdvice({
    required this.title,
    this.restLine,
    this.conflictLine,
  });
}

RecoveryLeadAdvice buildRecoveryLead({
  required List<MuscleRecovery> states,
  required Routine? nextRoutine,
  required bool hasActiveWorkout,
}) {
  final estimated = states.where(hasRecoveryEstimate).toList();
  if (estimated.isEmpty) {
    return const RecoveryLeadAdvice(
      title: 'Finish and rate a workout to see your recovery',
    );
  }

  final ready =
      estimated.where((m) => recoveryTierFor(m) == RecoveryTier.ready).toList()
        ..sort((a, b) {
          final byTime = a.lastTrainedAt!.compareTo(b.lastTrainedAt!);
          if (byTime != 0) return byTime;
          return _muscleOrder(
            a.muscleGroup,
          ).compareTo(_muscleOrder(b.muscleGroup));
        });

  final picked = <MuscleRecovery>[];
  final seenAreas = <String>{};
  for (final m in ready) {
    final area = recoveryAreaKey(m.muscleGroup);
    if (seenAreas.add(area)) {
      picked.add(m);
      if (picked.length == 2) break;
    }
  }

  final String title;
  if (picked.isEmpty) {
    title = 'Rest or go light today';
  } else if (picked.length == 1) {
    title = 'Train ${picked.first.muscleGroup.label.toLowerCase()}';
  } else {
    title =
        'Train ${picked[0].muscleGroup.label.toLowerCase()} '
        'and ${picked[1].muscleGroup.label.toLowerCase()}';
  }

  final resting =
      estimated
          .where((m) => recoveryTierFor(m) == RecoveryTier.resting)
          .toList()
        ..sort((a, b) {
          final byPct = a.recoveryPct.compareTo(b.recoveryPct);
          if (byPct != 0) return byPct;
          return _muscleOrder(
            a.muscleGroup,
          ).compareTo(_muscleOrder(b.muscleGroup));
        });

  String? restLine;
  if (resting.isNotEmpty) {
    final names = resting
        .map((m) => m.muscleGroup.label.toLowerCase())
        .toList();
    if (names.length == 1) {
      restLine = 'Let your ${names[0]} rest.';
    } else if (names.length == 2) {
      restLine = 'Let your ${names[0]} and ${names[1]} rest.';
    } else if (names.length == 3) {
      restLine = 'Let your ${names[0]}, ${names[1]} and ${names[2]} rest.';
    } else {
      final extra = names.length - 3;
      restLine =
          'Let your ${names[0]}, ${names[1]}, ${names[2]} '
          'and ${pluralize(extra, 'more muscle')} rest.';
    }
  }

  String? conflictLine;
  if (!hasActiveWorkout && nextRoutine != null) {
    final routineMuscles = {
      for (final ex in nextRoutine.exercises) ex.muscleGroup,
    };
    final notReady =
        estimated
            .where(
              (m) =>
                  routineMuscles.contains(m.muscleGroup) &&
                  recoveryTierFor(m) != RecoveryTier.ready,
            )
            .toList()
          ..sort((a, b) {
            final byPct = a.recoveryPct.compareTo(b.recoveryPct);
            if (byPct != 0) return byPct;
            return _muscleOrder(
              a.muscleGroup,
            ).compareTo(_muscleOrder(b.muscleGroup));
          });
    if (notReady.isNotEmpty) {
      final worst = notReady.first;
      conflictLine =
          '${nextRoutine.name} trains '
          '${worst.muscleGroup.label.toLowerCase()}, '
          'which is ${worst.recoveryPct.round()}% recovered.';
    }
  }

  return RecoveryLeadAdvice(
    title: title,
    restLine: restLine,
    conflictLine: conflictLine,
  );
}

/// Picks the routine after the most recent completed workout in [history],
/// in the order [routines] came from the server, wrapping round. Only
/// routines with at least one exercise are eligible.
Routine? pickNextRoutine(List<Routine> routines, List<WorkoutSession> history) {
  final eligible = [
    for (final r in routines)
      if (r.exercises.isNotEmpty) r,
  ];
  if (eligible.isEmpty) return null;

  final completed = [
    for (final s in history)
      if (s.status == 'completed') s,
  ];
  if (completed.isEmpty) return eligible.first;

  completed.sort((a, b) {
    final aTime = a.endTime ?? a.startTime;
    final bTime = b.endTime ?? b.startTime;
    return bTime.compareTo(aTime);
  });

  final lastRoutineId = completed.first.routineId;
  if (lastRoutineId == null) return eligible.first;

  final idx = eligible.indexWhere((r) => r.id == lastRoutineId);
  if (idx < 0) return eligible.first;
  return eligible[(idx + 1) % eligible.length];
}

class ReadyDayGroup {
  final DateTime localDay;
  final List<MuscleGroup> muscles;
  final String label;
  final String trainedLabel;

  const ReadyDayGroup({
    required this.localDay,
    required this.muscles,
    required this.label,
    required this.trainedLabel,
  });
}

class RecoverySections {
  final List<MuscleRecovery> stillRecovering;
  final List<ReadyDayGroup> readyGroups;
  final List<MuscleRecovery> noEstimate;
  final MuscleGroup? initialSelection;

  const RecoverySections({
    required this.stillRecovering,
    required this.readyGroups,
    required this.noEstimate,
    this.initialSelection,
  });
}

String _formatSentenceMuscleList(List<MuscleGroup> groups) {
  if (groups.isEmpty) return '';
  final first = groups.first.label;
  if (groups.length == 1) return first;
  final rest = groups.skip(1).map((g) => g.label.toLowerCase());
  return '$first, ${rest.join(', ')}';
}

RecoverySections buildRecoverySections(
  List<MuscleRecovery> states,
  DateTime now,
) {
  final byGroup = <MuscleGroup, MuscleRecovery>{
    for (final s in states) s.muscleGroup: s,
  };
  final all = [
    for (final g in MuscleGroup.values)
      byGroup[g] ??
          MuscleRecovery(
            muscleGroup: g,
            recoveryPct: 100.0,
            baseRecoveryHours: 48,
            effectiveRecoveryHours: 48.0,
          ),
  ];

  final stillRecovering = <MuscleRecovery>[];
  final ready = <MuscleRecovery>[];
  final noEstimate = <MuscleRecovery>[];

  for (final m in all) {
    switch (recoveryTierFor(m)) {
      case RecoveryTier.resting:
      case RecoveryTier.almost:
        stillRecovering.add(m);
      case RecoveryTier.ready:
        ready.add(m);
      case RecoveryTier.noEstimate:
        noEstimate.add(m);
    }
  }

  stillRecovering.sort((a, b) {
    final byPct = a.recoveryPct.compareTo(b.recoveryPct);
    if (byPct != 0) return byPct;
    return _muscleOrder(a.muscleGroup).compareTo(_muscleOrder(b.muscleGroup));
  });

  final readyByDay = <DateTime, List<MuscleRecovery>>{};
  for (final m in ready) {
    final day = stripTime(m.lastTrainedAt!.toLocal());
    readyByDay.putIfAbsent(day, () => []).add(m);
  }
  final sortedDays = readyByDay.keys.toList()..sort((a, b) => a.compareTo(b));
  final readyGroups = <ReadyDayGroup>[
    for (final day in sortedDays)
      () {
        final list = readyByDay[day]!
          ..sort(
            (a, b) => _muscleOrder(
              a.muscleGroup,
            ).compareTo(_muscleOrder(b.muscleGroup)),
          );
        final muscles = list.map((m) => m.muscleGroup).toList();
        return ReadyDayGroup(
          localDay: day,
          muscles: muscles,
          label: _formatSentenceMuscleList(muscles),
          trainedLabel: formatTrainedDay(list.first.lastTrainedAt!, now),
        );
      }(),
  ];

  MuscleGroup? initialSelection;
  final estimated = all.where(hasRecoveryEstimate).toList()
    ..sort((a, b) {
      final byPct = a.recoveryPct.compareTo(b.recoveryPct);
      if (byPct != 0) return byPct;
      return _muscleOrder(a.muscleGroup).compareTo(_muscleOrder(b.muscleGroup));
    });
  if (estimated.isNotEmpty) {
    initialSelection = estimated.first.muscleGroup;
  }

  return RecoverySections(
    stillRecovering: stillRecovering,
    readyGroups: readyGroups,
    noEstimate: noEstimate,
    initialSelection: initialSelection,
  );
}
