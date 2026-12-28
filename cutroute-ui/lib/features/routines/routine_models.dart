import 'package:flutter/foundation.dart';
import '../../core/models/muscle_group.dart';
import 'routine_validation.dart';

class Exercise {
  final String id;
  final String name;
  final MuscleGroup muscleGroup;
  final String? equipment;

  const Exercise({
    required this.id,
    required this.name,
    required this.muscleGroup,
    this.equipment,
  });

  factory Exercise.fromJson(Map<String, dynamic> json) {
    return Exercise(
      id: json['id'] as String,
      name: json['name'] as String,
      muscleGroup: MuscleGroup.fromKey(json['muscle_group'] as String),
      equipment: json['equipment'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'muscle_group': muscleGroup.key,
      'equipment': ?equipment,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Exercise &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          muscleGroup == other.muscleGroup &&
          equipment == other.equipment;

  @override
  int get hashCode =>
      id.hashCode ^
      name.hashCode ^
      muscleGroup.hashCode ^
      (equipment?.hashCode ?? 0);
}

class RoutineExercise {
  final String id;
  final String exerciseId;
  final String name;
  final MuscleGroup muscleGroup;
  final int sortOrder;
  final int targetSets;
  final int? targetRepsMin;
  final int? targetRepsMax;
  final double? startWeightKg;
  final int? supersetGroup;

  const RoutineExercise({
    required this.id,
    required this.exerciseId,
    required this.name,
    required this.muscleGroup,
    required this.sortOrder,
    required this.targetSets,
    this.targetRepsMin,
    this.targetRepsMax,
    this.startWeightKg,
    this.supersetGroup,
  });

  factory RoutineExercise.fromJson(Map<String, dynamic> json) {
    return RoutineExercise(
      id: json['id'] as String,
      exerciseId: json['exercise_id'] as String,
      name: json['name'] as String,
      muscleGroup: MuscleGroup.fromKey(json['muscle_group'] as String),
      sortOrder: json['sort_order'] as int,
      targetSets: json['target_sets'] as int,
      targetRepsMin: json['target_reps_min'] as int?,
      targetRepsMax: json['target_reps_max'] as int?,
      startWeightKg: (json['start_weight_kg'] as num?)?.toDouble(),
      supersetGroup: json['superset_group'] as int?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'exercise_id': exerciseId,
      'name': name,
      'muscle_group': muscleGroup.key,
      'sort_order': sortOrder,
      'target_sets': targetSets,
      'target_reps_min': ?targetRepsMin,
      'target_reps_max': ?targetRepsMax,
      'start_weight_kg': ?startWeightKg,
      'superset_group': ?supersetGroup,
    };
  }

  int get sets => targetSets;
  int get repsPerSet => targetRepsMin ?? targetRepsMax ?? 10;
  double get baselineWeightKg => startWeightKg ?? 0.0;

  RoutineExercise copyWith({
    String? id,
    String? exerciseId,
    String? name,
    MuscleGroup? muscleGroup,
    int? sortOrder,
    int? targetSets,
    int? targetRepsMin,
    int? targetRepsMax,
    double? startWeightKg,
    int? supersetGroup,
  }) {
    return RoutineExercise(
      id: id ?? this.id,
      exerciseId: exerciseId ?? this.exerciseId,
      name: name ?? this.name,
      muscleGroup: muscleGroup ?? this.muscleGroup,
      sortOrder: sortOrder ?? this.sortOrder,
      targetSets: targetSets ?? this.targetSets,
      targetRepsMin: targetRepsMin ?? this.targetRepsMin,
      targetRepsMax: targetRepsMax ?? this.targetRepsMax,
      startWeightKg: startWeightKg ?? this.startWeightKg,
      supersetGroup: supersetGroup ?? this.supersetGroup,
    );
  }
}

class Routine {
  final String id;
  final String name;
  final String? notes;
  final List<RoutineExercise> exercises;

  const Routine({
    required this.id,
    required this.name,
    this.notes,
    this.exercises = const [],
  });

  factory Routine.fromJson(Map<String, dynamic> json) {
    return Routine(
      id: json['id'] as String,
      name: json['name'] as String,
      notes: json['notes'] as String?,
      exercises: (json['exercises'] as List? ?? [])
          .map((e) => RoutineExercise.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'notes': ?notes,
      'exercises': exercises.map((e) => e.toJson()).toList(),
    };
  }

  /// This routine as an editable draft (for the editor's Edit mode).
  RoutineDraft toDraft() {
    final ordered = [...exercises]
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return RoutineDraft(
      name: name,
      notes: notes,
      exercises: [
        for (var i = 0; i < ordered.length; i++)
          RoutineExerciseDraft(
            exerciseId: ordered[i].exerciseId,
            name: ordered[i].name,
            muscleGroup: ordered[i].muscleGroup,
            sortOrder: i + 1,
            targetSets: ordered[i].targetSets,
            targetRepsMin: ordered[i].targetRepsMin,
            targetRepsMax: ordered[i].targetRepsMax,
            startWeightKg: ordered[i].startWeightKg,
            supersetGroup: ordered[i].supersetGroup,
          ),
      ],
    );
  }
}

class RoutineExerciseDraft {
  static int _nextCardId = 0;

  /// Returns a fresh client-only card identity that is never reused during
  /// the lifetime of the app.
  static int nextCardId() => ++_nextCardId;

  /// Client-only identity for this card in the editor draft. Excluded from
  /// [==], [hashCode], and [toJson].
  final int? cardId;
  final String exerciseId;
  final String? name;
  final MuscleGroup? muscleGroup;
  final int sortOrder;
  final int targetSets;
  final int? targetRepsMin;
  final int? targetRepsMax;
  final double? startWeightKg;
  final int? supersetGroup;

  /// What was typed into a number field that cannot be used (too big, not a
  /// number), by field, so the screen can keep showing it with a message and
  /// Save stays off. The numbers above keep the last usable values.
  final Map<RoutineNumberField, String> invalidInput;

  const RoutineExerciseDraft({
    this.cardId,
    required this.exerciseId,
    this.name,
    this.muscleGroup,
    required this.sortOrder,
    required this.targetSets,
    this.targetRepsMin,
    this.targetRepsMax,
    this.startWeightKg,
    this.supersetGroup,
    this.invalidInput = const {},
  });

  bool get hasInvalidInput => invalidInput.isNotEmpty;

  RoutineExerciseDraft copyWith({
    int? cardId,
    String? exerciseId,
    String? name,
    MuscleGroup? muscleGroup,
    int? sortOrder,
    int? targetSets,
    int? targetRepsMin,
    int? targetRepsMax,
    double? startWeightKg,
    int? supersetGroup,
    Map<RoutineNumberField, String>? invalidInput,
  }) {
    return RoutineExerciseDraft(
      cardId: cardId ?? this.cardId,
      exerciseId: exerciseId ?? this.exerciseId,
      name: name ?? this.name,
      muscleGroup: muscleGroup ?? this.muscleGroup,
      sortOrder: sortOrder ?? this.sortOrder,
      targetSets: targetSets ?? this.targetSets,
      targetRepsMin: targetRepsMin ?? this.targetRepsMin,
      targetRepsMax: targetRepsMax ?? this.targetRepsMax,
      startWeightKg: startWeightKg ?? this.startWeightKg,
      supersetGroup: supersetGroup ?? this.supersetGroup,
      invalidInput: invalidInput ?? this.invalidInput,
    );
  }

  /// Returns a copy with [supersetGroup] set to any value including null.
  RoutineExerciseDraft withSupersetGroup(int? supersetGroup) {
    return RoutineExerciseDraft(
      cardId: cardId,
      exerciseId: exerciseId,
      name: name,
      muscleGroup: muscleGroup,
      sortOrder: sortOrder,
      targetSets: targetSets,
      targetRepsMin: targetRepsMin,
      targetRepsMax: targetRepsMax,
      startWeightKg: startWeightKg,
      supersetGroup: supersetGroup,
      invalidInput: invalidInput,
    );
  }

  /// Returns a copy with only the exercise identity replaced, preserving
  /// [cardId], position, targets, [supersetGroup], and any [invalidInput].
  /// Unlike [copyWith], passing null for [name] or [muscleGroup] clears them
  /// (used by Undo).
  RoutineExerciseDraft withExercise({
    required String exerciseId,
    required String? name,
    required MuscleGroup? muscleGroup,
  }) {
    return RoutineExerciseDraft(
      cardId: cardId,
      exerciseId: exerciseId,
      name: name,
      muscleGroup: muscleGroup,
      sortOrder: sortOrder,
      targetSets: targetSets,
      targetRepsMin: targetRepsMin,
      targetRepsMax: targetRepsMax,
      startWeightKg: startWeightKg,
      supersetGroup: supersetGroup,
      invalidInput: invalidInput,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RoutineExerciseDraft &&
          exerciseId == other.exerciseId &&
          name == other.name &&
          muscleGroup == other.muscleGroup &&
          sortOrder == other.sortOrder &&
          targetSets == other.targetSets &&
          targetRepsMin == other.targetRepsMin &&
          targetRepsMax == other.targetRepsMax &&
          startWeightKg == other.startWeightKg &&
          supersetGroup == other.supersetGroup &&
          mapEquals(invalidInput, other.invalidInput);

  @override
  int get hashCode => Object.hash(
    exerciseId,
    name,
    muscleGroup,
    sortOrder,
    targetSets,
    targetRepsMin,
    targetRepsMax,
    startWeightKg,
    supersetGroup,
    invalidInput.length,
  );

  Map<String, dynamic> toJson() {
    return {
      'exercise_id': exerciseId,
      'sort_order': sortOrder,
      'target_sets': targetSets,
      'target_reps_min': ?targetRepsMin,
      'target_reps_max': ?targetRepsMax,
      'start_weight_kg': ?startWeightKg,
      'superset_group': ?supersetGroup,
    };
  }
}

class RoutineDraft {
  final String name;
  final String? notes;
  final List<RoutineExerciseDraft> exercises;

  const RoutineDraft({
    required this.name,
    this.notes,
    this.exercises = const [],
  });

  bool get hasInvalidInput => exercises.any((e) => e.hasInvalidInput);

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'notes': ?notes,
      'exercises': exercises.map((e) => e.toJson()).toList(),
    };
  }

  /// The body for `PUT /api/routines/{id}`. Unlike [toJson] it always sends
  /// `notes`, so clearing the notes really clears them on the server.
  Map<String, dynamic> toUpdateJson() {
    return {
      'name': name,
      'notes': notes,
      'exercises': exercises.map((e) => e.toJson()).toList(),
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RoutineDraft &&
          name == other.name &&
          (notes ?? '') == (other.notes ?? '') &&
          listEquals(exercises, other.exercises);

  @override
  int get hashCode => Object.hash(name, notes ?? '', exercises.length);
}
