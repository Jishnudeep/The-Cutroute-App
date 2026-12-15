/// The limits the backend enforces on a routine (see
/// `backend/schemas/routines.py` and `backend/schemas/common.py`).
class RoutineLimits {
  static const int minSets = 1;
  static const int maxSets = 20;
  static const int minReps = 0;
  static const int maxReps = 100;
  static const double maxWeightKg = 1000.0;
  static const int maxNameLength = 100;
  static const int maxNotesLength = 2000;

  const RoutineLimits._();
}

/// The four number fields on an exercise card.
enum RoutineNumberField {
  sets,
  repsMin,
  repsMax,
  startWeight;

  /// What to say under the field when its text cannot be used.
  String get errorMessage {
    switch (this) {
      case RoutineNumberField.sets:
        return 'Use ${RoutineLimits.minSets} to ${RoutineLimits.maxSets} sets.';
      case RoutineNumberField.repsMin:
      case RoutineNumberField.repsMax:
        return 'Use ${RoutineLimits.minReps} to ${RoutineLimits.maxReps} reps.';
      case RoutineNumberField.startWeight:
        return 'Use 0 to ${RoutineLimits.maxWeightKg.toInt()} kg, for example 62.5.';
    }
  }
}

/// Reads what someone typed into a number field. Returns the whole number
/// (sets, reps) or the weight in kilograms, or null when the text cannot be
/// used. Reps and sets are digits only; a weight takes one comma or dot as the
/// decimal mark ("62,5" is 62.5), and an empty weight means 0.
num? parseRoutineNumber(RoutineNumberField field, String text) {
  final trimmed = text.trim();
  switch (field) {
    case RoutineNumberField.sets:
    case RoutineNumberField.repsMin:
    case RoutineNumberField.repsMax:
      if (!RegExp(r'^\d+$').hasMatch(trimmed)) return null;
      final value = int.tryParse(trimmed);
      if (value == null) return null;
      final min = field == RoutineNumberField.sets
          ? RoutineLimits.minSets
          : RoutineLimits.minReps;
      final max = field == RoutineNumberField.sets
          ? RoutineLimits.maxSets
          : RoutineLimits.maxReps;
      return value >= min && value <= max ? value : null;
    case RoutineNumberField.startWeight:
      if (trimmed.isEmpty) return 0.0;
      if (!RegExp(r'^(\d+[.,]?\d*|[.,]\d+)$').hasMatch(trimmed)) return null;
      final value = double.tryParse(trimmed.replaceAll(',', '.'));
      if (value == null) return null;
      return value >= 0 && value <= RoutineLimits.maxWeightKg ? value : null;
  }
}
