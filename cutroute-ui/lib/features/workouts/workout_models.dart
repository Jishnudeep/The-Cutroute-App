import '../../core/models/muscle_group.dart';
import '../../core/utils/date_formatting.dart';
import 'dropset_logic.dart';

class LoggedSet implements SetEntry {
  final String? id;
  final String clientId;
  final String exerciseId;
  @override
  final int setNumber;
  @override
  final int dropIndex;
  final int? supersetGroup;
  @override
  final int reps;
  @override
  final double weightKg;
  final int? restSeconds;
  final bool completed;
  final DateTime? loggedAt;

  const LoggedSet({
    this.id,
    required this.clientId,
    required this.exerciseId,
    required this.setNumber,
    this.dropIndex = 0,
    this.supersetGroup,
    required this.reps,
    required this.weightKg,
    this.restSeconds,
    this.completed = true,
    this.loggedAt,
  });

  factory LoggedSet.fromJson(Map<String, dynamic> json) {
    return LoggedSet(
      id: json['id'] as String?,
      clientId: json['client_id'] as String? ?? json['id'] as String? ?? '',
      exerciseId: json['exercise_id'] as String,
      setNumber: json['set_number'] as int,
      dropIndex: (json['drop_index'] as num?)?.toInt() ?? 0,
      supersetGroup: (json['superset_group'] as num?)?.toInt(),
      reps: (json['reps'] as num?)?.toInt() ?? 0,
      weightKg: (json['weight_kg'] as num?)?.toDouble() ?? 0.0,
      restSeconds: json['rest_seconds'] as int?,
      completed: json['completed'] as bool? ?? true,
      loggedAt: json['logged_at'] != null
          ? DateTime.parse(json['logged_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'client_id': clientId,
      'exercise_id': exerciseId,
      'set_number': setNumber,
      'drop_index': dropIndex,
      'superset_group': ?supersetGroup,
      'reps': reps,
      'weight_kg': weightKg,
      'rest_seconds': ?restSeconds,
      'completed': completed,
    };
  }
}

class WorkoutSession {
  final String id;
  final String? routineId;
  final String? routineName;
  final DateTime startTime;
  final DateTime? endTime;
  final String status;
  final String localDate;
  final int? durationMinutes;
  final List<LoggedSet> sets;

  const WorkoutSession({
    required this.id,
    this.routineId,
    this.routineName,
    required this.startTime,
    this.endTime,
    required this.status,
    required this.localDate,
    this.durationMinutes,
    this.sets = const [],
  });

  factory WorkoutSession.fromJson(Map<String, dynamic> json) {
    return WorkoutSession(
      id: json['id'] as String,
      routineId: json['routine_id'] as String?,
      routineName: json['routine_name'] as String?,
      startTime: DateTime.parse(json['start_time'] as String),
      endTime: json['end_time'] != null
          ? DateTime.parse(json['end_time'] as String)
          : null,
      status: json['status'] as String,
      localDate: json['local_date'] as String,
      durationMinutes: json['duration_minutes'] as int?,
      sets: (json['sets'] as List? ?? [])
          .map((s) => LoggedSet.fromJson(s as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'routine_id': ?routineId,
      'routine_name': ?routineName,
      'start_time': startTime.toIso8601String(),
      'end_time': ?endTime?.toIso8601String(),
      'status': status,
      'local_date': localDate,
      'duration_minutes': ?durationMinutes,
      'sets': sets.map((s) => s.toJson()).toList(),
    };
  }
}

class WorkoutDetailSet implements SetEntry {
  final String id;
  final String exerciseId;
  final String exerciseName;
  @override
  final int setNumber;
  @override
  final int dropIndex;
  final int? supersetGroup;
  @override
  final int reps;
  @override
  final double weightKg;
  final int? restSeconds;
  final bool completed;
  final DateTime? loggedAt;

  const WorkoutDetailSet({
    required this.id,
    required this.exerciseId,
    required this.exerciseName,
    required this.setNumber,
    this.dropIndex = 0,
    this.supersetGroup,
    required this.reps,
    required this.weightKg,
    this.restSeconds,
    this.completed = true,
    this.loggedAt,
  });

  factory WorkoutDetailSet.fromJson(Map<String, dynamic> json) {
    return WorkoutDetailSet(
      id: json['id'] as String? ?? json['client_id'] as String? ?? '',
      exerciseId: json['exercise_id'] as String,
      exerciseName: json['exercise_name'] as String? ?? 'Exercise',
      setNumber: (json['set_number'] as num?)?.toInt() ?? 0,
      dropIndex: (json['drop_index'] as num?)?.toInt() ?? 0,
      supersetGroup: (json['superset_group'] as num?)?.toInt(),
      reps: (json['reps'] as num?)?.toInt() ?? 0,
      weightKg: (json['weight_kg'] as num?)?.toDouble() ?? 0.0,
      restSeconds: (json['rest_seconds'] as num?)?.toInt(),
      completed: json['completed'] as bool? ?? true,
      loggedAt: json['logged_at'] != null
          ? DateTime.parse(json['logged_at'] as String)
          : null,
    );
  }
}

class WorkoutDetail {
  final String id;
  final String? routineId;
  final String? routineName;
  final DateTime startTime;
  final DateTime? endTime;
  final String status;
  final String localDate;
  final int? durationMinutes;
  final List<WorkoutDetailSet> sets;
  final int? effort;
  final String? effortLabel;
  final String? privateNote;
  final List<String> recordExerciseIds;

  const WorkoutDetail({
    required this.id,
    this.routineId,
    this.routineName,
    required this.startTime,
    this.endTime,
    required this.status,
    required this.localDate,
    this.durationMinutes,
    this.sets = const [],
    this.effort,
    this.effortLabel,
    this.privateNote,
    this.recordExerciseIds = const [],
  });

  factory WorkoutDetail.fromJson(Map<String, dynamic> json) {
    return WorkoutDetail(
      id: json['id'] as String,
      routineId: json['routine_id'] as String?,
      routineName: json['routine_name'] as String?,
      startTime: DateTime.parse(json['start_time'] as String),
      endTime: json['end_time'] != null
          ? DateTime.parse(json['end_time'] as String)
          : null,
      status: json['status'] as String,
      localDate: json['local_date'] as String,
      durationMinutes: (json['duration_minutes'] as num?)?.toInt(),
      sets: (json['sets'] as List? ?? const [])
          .map((s) => WorkoutDetailSet.fromJson(s as Map<String, dynamic>))
          .toList(),
      effort: (json['effort'] as num?)?.toInt(),
      effortLabel: json['effort_label'] as String?,
      privateNote: json['private_note'] as String?,
      recordExerciseIds: (json['record_exercise_ids'] as List? ?? const [])
          .map((id) => id.toString())
          .toList(),
    );
  }
}

class PreviousSetItem implements SetEntry {
  @override
  final int setNumber;
  @override
  final int dropIndex;
  @override
  final int reps;
  @override
  final double weightKg;

  const PreviousSetItem({
    required this.setNumber,
    this.dropIndex = 0,
    required this.reps,
    required this.weightKg,
  });

  factory PreviousSetItem.fromJson(Map<String, dynamic> json) {
    return PreviousSetItem(
      setNumber: json['set_number'] as int,
      dropIndex: (json['drop_index'] as num?)?.toInt() ?? 0,
      reps: (json['reps'] as num).toInt(),
      weightKg: (json['weight_kg'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'set_number': setNumber,
      'drop_index': dropIndex,
      'reps': reps,
      'weight_kg': weightKg,
    };
  }
}

class PreviousSets {
  final String localDate;
  final List<PreviousSetItem> sets;

  const PreviousSets({required this.localDate, required this.sets});

  factory PreviousSets.fromJson(Map<String, dynamic> json) {
    return PreviousSets(
      localDate: json['local_date'] as String,
      sets: (json['sets'] as List? ?? [])
          .map((s) => PreviousSetItem.fromJson(s as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'local_date': localDate,
      'sets': sets.map((s) => s.toJson()).toList(),
    };
  }
}

class FinishResult {
  final WorkoutSession session;
  final int setsLogged;
  final int durationMinutes;
  final List<MuscleGroup> muscleGroups;

  const FinishResult({
    required this.session,
    required this.setsLogged,
    required this.durationMinutes,
    required this.muscleGroups,
  });

  factory FinishResult.fromJson(Map<String, dynamic> json) {
    return FinishResult(
      session: WorkoutSession.fromJson(json['session'] as Map<String, dynamic>),
      setsLogged: json['sets_logged'] as int,
      durationMinutes: json['duration_minutes'] as int,
      muscleGroups: (json['muscle_groups'] as List? ?? [])
          .map((m) => MuscleGroup.fromKey(m as String))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'session': session.toJson(),
      'sets_logged': setsLogged,
      'duration_minutes': durationMinutes,
      'muscle_groups': muscleGroups.map((m) => m.key).toList(),
    };
  }
}

class MuscleRecovery {
  final MuscleGroup muscleGroup;
  final double recoveryPct;
  final DateTime? lastTrainedAt;
  final DateTime? fullRecoveryAt;
  final int? lastRpe;
  final int baseRecoveryHours;
  final double effectiveRecoveryHours;

  const MuscleRecovery({
    required this.muscleGroup,
    required this.recoveryPct,
    this.lastTrainedAt,
    this.fullRecoveryAt,
    this.lastRpe,
    required this.baseRecoveryHours,
    required this.effectiveRecoveryHours,
  });

  factory MuscleRecovery.fromJson(Map<String, dynamic> json) {
    return MuscleRecovery(
      muscleGroup: MuscleGroup.fromKey(json['muscle_group'] as String),
      recoveryPct: (json['recovery_pct'] as num).toDouble(),
      lastTrainedAt: json['last_trained_at'] != null
          ? DateTime.parse(json['last_trained_at'] as String)
          : null,
      fullRecoveryAt: json['full_recovery_at'] != null
          ? DateTime.parse(json['full_recovery_at'] as String)
          : null,
      lastRpe: json['last_rpe'] as int?,
      baseRecoveryHours: (json['base_recovery_hours'] as num?)?.toInt() ?? 48,
      effectiveRecoveryHours:
          (json['effective_recovery_hours'] as num?)?.toDouble() ?? 48.0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'muscle_group': muscleGroup.key,
      'recovery_pct': recoveryPct,
      'last_trained_at': ?lastTrainedAt?.toIso8601String(),
      'full_recovery_at': ?fullRecoveryAt?.toIso8601String(),
      'last_rpe': ?lastRpe,
      'base_recovery_hours': baseRecoveryHours,
      'effective_recovery_hours': effectiveRecoveryHours,
    };
  }
}

class WorkoutWeekStats {
  final DateTime weekStart;
  final double volumeKg;
  final int sets;
  final int minutes;
  final int sessions;

  const WorkoutWeekStats({
    required this.weekStart,
    required this.volumeKg,
    required this.sets,
    required this.minutes,
    required this.sessions,
  });

  factory WorkoutWeekStats.fromJson(Map<String, dynamic> json) {
    return WorkoutWeekStats(
      weekStart: parseWireDate(json['week_start'] as String),
      volumeKg: (json['volume_kg'] as num?)?.toDouble() ?? 0.0,
      sets: (json['sets'] as num?)?.toInt() ?? 0,
      minutes: (json['minutes'] as num?)?.toInt() ?? 0,
      sessions: (json['sessions'] as num?)?.toInt() ?? 0,
    );
  }
}

class WorkoutTotals {
  final double volumeKg;
  final int sets;
  final int minutes;
  final int sessions;

  const WorkoutTotals({
    required this.volumeKg,
    required this.sets,
    required this.minutes,
    required this.sessions,
  });

  factory WorkoutTotals.fromJson(Map<String, dynamic> json) {
    return WorkoutTotals(
      volumeKg: (json['volume_kg'] as num?)?.toDouble() ?? 0.0,
      sets: (json['sets'] as num?)?.toInt() ?? 0,
      minutes: (json['minutes'] as num?)?.toInt() ?? 0,
      sessions: (json['sessions'] as num?)?.toInt() ?? 0,
    );
  }
}

class MuscleWeeklyVolume {
  final String muscleGroup;
  final int sets7d;
  final double? avgSets4w;

  const MuscleWeeklyVolume({
    required this.muscleGroup,
    required this.sets7d,
    this.avgSets4w,
  });

  factory MuscleWeeklyVolume.fromJson(Map<String, dynamic> json) {
    return MuscleWeeklyVolume(
      muscleGroup: json['muscle_group'] as String,
      sets7d: (json['sets_7d'] as num?)?.toInt() ?? 0,
      avgSets4w: (json['avg_sets_4w'] as num?)?.toDouble(),
    );
  }
}

class WorkoutStats {
  final List<WorkoutWeekStats> weeks;
  final WorkoutTotals last7Days;
  final List<MuscleWeeklyVolume> muscles;
  final DateTime? firstWorkoutDate;

  const WorkoutStats({
    required this.weeks,
    required this.last7Days,
    required this.muscles,
    this.firstWorkoutDate,
  });

  factory WorkoutStats.fromJson(Map<String, dynamic> json) {
    final firstRaw = json['first_workout_date'];
    return WorkoutStats(
      weeks: (json['weeks'] as List? ?? const [])
          .map(
            (item) => WorkoutWeekStats.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
      last7Days: WorkoutTotals.fromJson(
        Map<String, dynamic>.from((json['last_7_days'] as Map?) ?? const {}),
      ),
      muscles: (json['muscles'] as List? ?? const [])
          .map(
            (item) => MuscleWeeklyVolume.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
      firstWorkoutDate: firstRaw is String && firstRaw.isNotEmpty
          ? parseWireDate(firstRaw)
          : null,
    );
  }
}
