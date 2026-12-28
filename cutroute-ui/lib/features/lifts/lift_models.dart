import '../../core/utils/date_formatting.dart';
import '../workouts/dropset_logic.dart';

class LiftSet implements SetEntry {
  @override
  final int setNumber;
  @override
  final int dropIndex;
  @override
  final int reps;
  @override
  final double weightKg;

  const LiftSet({
    required this.setNumber,
    this.dropIndex = 0,
    required this.reps,
    required this.weightKg,
  });

  factory LiftSet.fromJson(Map<String, dynamic> json) {
    return LiftSet(
      setNumber: (json['set_number'] as num?)?.toInt() ?? 0,
      dropIndex: (json['drop_index'] as num?)?.toInt() ?? 0,
      reps: (json['reps'] as num?)?.toInt() ?? 0,
      weightKg: (json['weight_kg'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class LiftHistoryPoint {
  final String sessionId;
  final String localDateWire;
  final DateTime localDate;
  final double topWeightKg;
  final int topReps;
  final double est1rmKg;
  final double volumeKg;
  final bool isPr;
  final List<LiftSet> sets;

  const LiftHistoryPoint({
    required this.sessionId,
    required this.localDateWire,
    required this.localDate,
    required this.topWeightKg,
    required this.topReps,
    required this.est1rmKg,
    required this.volumeKg,
    required this.isPr,
    required this.sets,
  });

  factory LiftHistoryPoint.fromJson(Map<String, dynamic> json) {
    final wire = json['local_date'] as String;
    return LiftHistoryPoint(
      sessionId: json['session_id'] as String,
      localDateWire: wire,
      localDate: parseWireDate(wire),
      topWeightKg: (json['top_weight_kg'] as num?)?.toDouble() ?? 0.0,
      topReps: (json['top_reps'] as num?)?.toInt() ?? 0,
      est1rmKg: (json['est_1rm_kg'] as num?)?.toDouble() ?? 0.0,
      volumeKg: (json['volume_kg'] as num?)?.toDouble() ?? 0.0,
      isPr: json['is_pr'] as bool? ?? false,
      sets: (json['sets'] as List? ?? const [])
          .map((s) => LiftSet.fromJson(s as Map<String, dynamic>))
          .toList(),
    );
  }
}

class LiftListPoint {
  final String sessionId;
  final DateTime localDate;
  final double topWeightKg;
  final int topReps;

  const LiftListPoint({
    required this.sessionId,
    required this.localDate,
    required this.topWeightKg,
    required this.topReps,
  });

  factory LiftListPoint.fromJson(Map<String, dynamic> json) {
    return LiftListPoint(
      sessionId: json['session_id'] as String,
      localDate: parseWireDate(json['local_date'] as String),
      topWeightKg: (json['top_weight_kg'] as num?)?.toDouble() ?? 0.0,
      topReps: (json['top_reps'] as num?)?.toInt() ?? 0,
    );
  }
}

class LiftListItem {
  final String exerciseId;
  final String name;
  final String muscleGroup;
  final bool bodyweight;
  final List<LiftListPoint> points;

  const LiftListItem({
    required this.exerciseId,
    required this.name,
    required this.muscleGroup,
    required this.bodyweight,
    required this.points,
  });

  factory LiftListItem.fromJson(Map<String, dynamic> json) {
    return LiftListItem(
      exerciseId: json['exercise_id'] as String,
      name: json['name'] as String? ?? '',
      muscleGroup: json['muscle_group'] as String? ?? '',
      bodyweight: json['bodyweight'] == true,
      points: (json['points'] as List? ?? const [])
          .map(
            (p) => LiftListPoint.fromJson(Map<String, dynamic>.from(p as Map)),
          )
          .toList(),
    );
  }
}
