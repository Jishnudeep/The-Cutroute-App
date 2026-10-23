import '../../core/models/muscle_group.dart';

class LoggedSet {
  final String clientId;
  final String exerciseId;
  final int setNumber;
  final int reps;
  final double weightKg;
  final int? restSeconds;
  final bool completed;

  const LoggedSet({
    required this.clientId,
    required this.exerciseId,
    required this.setNumber,
    required this.reps,
    required this.weightKg,
    this.restSeconds,
    this.completed = true,
  });

  factory LoggedSet.fromJson(Map<String, dynamic> json) {
    return LoggedSet(
      clientId: json['client_id'] as String? ?? json['id'] as String? ?? '',
      exerciseId: json['exercise_id'] as String,
      setNumber: json['set_number'] as int,
      reps: (json['reps'] as num?)?.toInt() ?? 0,
      weightKg: (json['weight_kg'] as num?)?.toDouble() ?? 0.0,
      restSeconds: json['rest_seconds'] as int?,
      completed: json['completed'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'client_id': clientId,
      'exercise_id': exerciseId,
      'set_number': setNumber,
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
  final DateTime startTime;
  final DateTime? endTime;
  final String status;
  final String localDate;
  final int? durationMinutes;
  final List<LoggedSet> sets;

  const WorkoutSession({
    required this.id,
    this.routineId,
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
      'start_time': startTime.toIso8601String(),
      'end_time': ?endTime?.toIso8601String(),
      'status': status,
      'local_date': localDate,
      'duration_minutes': ?durationMinutes,
      'sets': sets.map((s) => s.toJson()).toList(),
    };
  }
}

class PreviousSetItem {
  final int setNumber;
  final int reps;
  final double weightKg;

  const PreviousSetItem({
    required this.setNumber,
    required this.reps,
    required this.weightKg,
  });

  factory PreviousSetItem.fromJson(Map<String, dynamic> json) {
    return PreviousSetItem(
      setNumber: json['set_number'] as int,
      reps: (json['reps'] as num).toInt(),
      weightKg: (json['weight_kg'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {'set_number': setNumber, 'reps': reps, 'weight_kg': weightKg};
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
