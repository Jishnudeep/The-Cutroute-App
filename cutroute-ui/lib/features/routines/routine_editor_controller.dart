import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/muscle_group.dart';
import 'routine_list_controller.dart';
import 'routine_models.dart';
import 'routine_repository.dart';
import 'routine_validation.dart';

const RoutineDraft _emptyDraft = RoutineDraft(name: '', exercises: []);

enum ReplaceExerciseStatus { replaced, duplicate, missing }

enum UndoExerciseChangeStatus { undone, duplicate, missing, wrongDraft }

/// Records one exercise replacement so Undo can restore only the exercise on
/// the right card and only within the same draft.
class ExerciseChange {
  final int draftEpoch;
  final int cardId;
  final String previousExerciseId;
  final String? previousName;
  final MuscleGroup? previousMuscleGroup;
  final String newExerciseId;
  final String newName;

  const ExerciseChange({
    required this.draftEpoch,
    required this.cardId,
    required this.previousExerciseId,
    required this.previousName,
    required this.previousMuscleGroup,
    required this.newExerciseId,
    required this.newName,
  });
}

class ReplaceExerciseResult {
  final ReplaceExerciseStatus status;
  final ExerciseChange? change;

  const ReplaceExerciseResult._(this.status, {this.change});

  const ReplaceExerciseResult.replaced(ExerciseChange change)
    : this._(ReplaceExerciseStatus.replaced, change: change);

  const ReplaceExerciseResult.duplicate()
    : this._(ReplaceExerciseStatus.duplicate);

  const ReplaceExerciseResult.missing() : this._(ReplaceExerciseStatus.missing);
}

class RoutineEditorController extends Notifier<RoutineDraft> {
  /// The id of the routine being edited, or null while making a new one.
  String? _editingId;

  /// Incremented whenever a new draft starts or a routine is loaded for edit,
  /// so a lingering Undo action can never modify a different draft.
  int _draftEpoch = 0;

  /// What the draft looked like when the editor opened; the draft is "dirty"
  /// (has unsaved changes) when it differs.
  RoutineDraft _baseline = _emptyDraft;
  bool _saving = false;

  @override
  RoutineDraft build() {
    _editingId = null;
    _draftEpoch++;
    _baseline = _emptyDraft;
    _saving = false;
    return _emptyDraft;
  }

  String? get editingId => _editingId;

  /// True when the draft differs from how it was when the editor opened.
  bool get isDirty => state != _baseline;

  /// Starts an empty draft for a new routine.
  void startNew() {
    _editingId = null;
    _draftEpoch++;
    _baseline = _emptyDraft;
    state = _emptyDraft;
  }

  /// Loads [routine] into the draft for editing.
  void loadForEdit(Routine routine) {
    final draft = routine.toDraft();
    _editingId = routine.id;
    _draftEpoch++;
    _baseline = draft;
    state = draft;
  }

  /// Throws the draft away (after a save, or when someone leaves for good).
  void reset() => startNew();

  void setName(String name) {
    state = RoutineDraft(
      name: name,
      notes: state.notes,
      exercises: state.exercises,
    );
  }

  void setNotes(String? notes) {
    state = RoutineDraft(
      name: state.name,
      notes: notes,
      exercises: state.exercises,
    );
  }

  void addExercise(Exercise exercise) {
    final nextOrder = state.exercises.length + 1;
    final newExercise = RoutineExerciseDraft(
      cardId: RoutineExerciseDraft.nextCardId(),
      exerciseId: exercise.id,
      name: exercise.name,
      muscleGroup: exercise.muscleGroup,
      sortOrder: nextOrder,
      targetSets: 3,
      targetRepsMin: 8,
      targetRepsMax: 12,
      startWeightKg: 0.0,
    );
    state = RoutineDraft(
      name: state.name,
      notes: state.notes,
      exercises: [...state.exercises, newExercise],
    );
  }

  /// Replaces only the exercise identity on the card with [cardId], keeping
  /// position, targets, and any invalid typed text. Refuses any replacement
  /// that is already in the routine (including the card's current exercise).
  ReplaceExerciseResult replaceExercise(int cardId, Exercise replacement) {
    final index = state.exercises.indexWhere((e) => e.cardId == cardId);
    if (index < 0) return const ReplaceExerciseResult.missing();

    if (state.exercises.any((e) => e.exerciseId == replacement.id)) {
      return const ReplaceExerciseResult.duplicate();
    }

    final current = state.exercises[index];
    final change = ExerciseChange(
      draftEpoch: _draftEpoch,
      cardId: cardId,
      previousExerciseId: current.exerciseId,
      previousName: current.name,
      previousMuscleGroup: current.muscleGroup,
      newExerciseId: replacement.id,
      newName: replacement.name,
    );
    final list = List<RoutineExerciseDraft>.from(state.exercises);
    list[index] = current.withExercise(
      exerciseId: replacement.id,
      name: replacement.name,
      muscleGroup: replacement.muscleGroup,
    );
    state = RoutineDraft(name: state.name, notes: state.notes, exercises: list);
    return ReplaceExerciseResult.replaced(change);
  }

  /// Undoes a previous [ExerciseChange], keeping any target edits made since.
  /// Returns without changing state if the draft changed, the card was removed,
  /// or the previous exercise is now elsewhere in the routine.
  UndoExerciseChangeStatus undoExerciseChange(ExerciseChange change) {
    if (change.draftEpoch != _draftEpoch) {
      return UndoExerciseChangeStatus.wrongDraft;
    }
    final index = state.exercises.indexWhere((e) => e.cardId == change.cardId);
    if (index < 0) return UndoExerciseChangeStatus.missing;

    for (var i = 0; i < state.exercises.length; i++) {
      if (i != index &&
          state.exercises[i].exerciseId == change.previousExerciseId) {
        return UndoExerciseChangeStatus.duplicate;
      }
    }

    final list = List<RoutineExerciseDraft>.from(state.exercises);
    list[index] = list[index].withExercise(
      exerciseId: change.previousExerciseId,
      name: change.previousName,
      muscleGroup: change.previousMuscleGroup,
    );
    state = RoutineDraft(name: state.name, notes: state.notes, exercises: list);
    return UndoExerciseChangeStatus.undone;
  }

  /// Removes the exercise at [index] and returns it (so the screen can offer
  /// Undo), or null when there is nothing at that index.
  RoutineExerciseDraft? removeAt(int index) {
    if (index < 0 || index >= state.exercises.length) return null;
    final list = List<RoutineExerciseDraft>.from(state.exercises);
    final removed = list.removeAt(index);
    final reordered = [
      for (int i = 0; i < list.length; i++) list[i].copyWith(sortOrder: i + 1),
    ];
    state = RoutineDraft(
      name: state.name,
      notes: state.notes,
      exercises: reordered,
    );
    return removed;
  }

  /// Puts [exercise] back at [index] (clamped to the end), keeping its targets.
  void insertAt(int index, RoutineExerciseDraft exercise) {
    final list = List<RoutineExerciseDraft>.from(state.exercises);
    list.insert(index.clamp(0, list.length), exercise);
    final reordered = [
      for (int i = 0; i < list.length; i++) list[i].copyWith(sortOrder: i + 1),
    ];
    state = RoutineDraft(
      name: state.name,
      notes: state.notes,
      exercises: reordered,
    );
  }

  void reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= state.exercises.length) return;
    if (newIndex < 0 || newIndex >= state.exercises.length) return;
    final list = List<RoutineExerciseDraft>.from(state.exercises);
    final item = list.removeAt(oldIndex);
    list.insert(newIndex, item);
    final reordered = [
      for (int i = 0; i < list.length; i++) list[i].copyWith(sortOrder: i + 1),
    ];
    state = RoutineDraft(
      name: state.name,
      notes: state.notes,
      exercises: reordered,
    );
  }

  void setTargets(
    int index, {
    int? sets,
    int? repsMin,
    int? repsMax,
    double? startWeightKg,
  }) {
    if (index < 0 || index >= state.exercises.length) return;
    final list = List<RoutineExerciseDraft>.from(state.exercises);
    list[index] = list[index].copyWith(
      targetSets: sets,
      targetRepsMin: repsMin,
      targetRepsMax: repsMax,
      startWeightKg: startWeightKg,
    );
    state = RoutineDraft(name: state.name, notes: state.notes, exercises: list);
  }

  /// Reads [text] typed into one number field of the exercise at [index].
  /// A usable number goes into the draft; anything else is kept as typed (so
  /// the field keeps showing it) and marks the draft as not ready to save.
  void setTargetText(int index, RoutineNumberField field, String text) {
    if (index < 0 || index >= state.exercises.length) return;
    final current = state.exercises[index];
    final value = parseRoutineNumber(field, text);
    final invalid = Map<RoutineNumberField, String>.from(current.invalidInput);
    RoutineExerciseDraft next;
    if (value == null) {
      invalid[field] = text;
      next = current.copyWith(invalidInput: invalid);
    } else {
      invalid.remove(field);
      next = current.copyWith(
        invalidInput: invalid,
        targetSets: field == RoutineNumberField.sets ? value.toInt() : null,
        targetRepsMin: field == RoutineNumberField.repsMin
            ? value.toInt()
            : null,
        targetRepsMax: field == RoutineNumberField.repsMax
            ? value.toInt()
            : null,
        startWeightKg: field == RoutineNumberField.startWeight
            ? value.toDouble()
            : null,
      );
    }
    final list = List<RoutineExerciseDraft>.from(state.exercises);
    list[index] = next;
    state = RoutineDraft(name: state.name, notes: state.notes, exercises: list);
  }

  /// Saves the draft: a new routine, or an update when one was loaded for
  /// editing. Clears the draft once the server has accepted it. A second call
  /// while one is running is refused.
  Future<Routine> save() async {
    if (state.name.trim().isEmpty || state.exercises.isEmpty) {
      throw StateError('Routine must have a name and at least one exercise');
    }
    if (state.hasInvalidInput) {
      throw StateError('Fix the numbers marked below, then save again.');
    }
    if (_saving) {
      throw StateError('Your routine is already being saved.');
    }
    _saving = true;
    try {
      final repo = ref.read(routineRepositoryProvider);
      final id = _editingId;
      final saved = id == null
          ? await repo.create(state)
          : await repo.update(id, state);
      ref.invalidate(routineListControllerProvider);
      reset();
      return saved;
    } finally {
      _saving = false;
    }
  }
}

final routineEditorControllerProvider =
    NotifierProvider<RoutineEditorController, RoutineDraft>(
      RoutineEditorController.new,
    );
