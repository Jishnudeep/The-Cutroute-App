import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'routine_list_controller.dart';
import 'routine_models.dart';
import 'routine_repository.dart';
import 'routine_validation.dart';
import 'superset_logic.dart';

const RoutineDraft _emptyDraft = RoutineDraft(name: '', exercises: []);

enum AddExerciseStatus { added, duplicate }

enum ReplaceExerciseStatus { replaced, duplicate, missing }

enum UndoExerciseChangeStatus { undone, duplicate, missing }

enum UndoRemoveStatus { undone, duplicate, stale }

/// Records a removed card so Undo can put it back in the same draft and
/// restore links to neighbouring cards that are still directly adjacent.
class RemovedExercise {
  final RoutineExerciseDraft exercise;
  final int index;
  final int? prevCardId;
  final int? nextCardId;
  final bool linkedToPrev;
  final bool linkedToNext;
  final int otherCountOfSameExercise;
  final int draftEpoch;

  const RemovedExercise({
    required this.exercise,
    required this.index,
    required this.prevCardId,
    required this.nextCardId,
    required this.linkedToPrev,
    required this.linkedToNext,
    required this.otherCountOfSameExercise,
    required this.draftEpoch,
  });
}

/// Records one exercise replacement so Undo can restore only the exercise on
/// the right card. Card ids are never reused across drafts, so the card lookup
/// rejects a lingering Undo after the draft changes.
class ExerciseChange {
  final RoutineExerciseDraft previous;
  final String newExerciseId;

  const ExerciseChange({required this.previous, required this.newExerciseId});
}

class RoutineEditorController extends Notifier<RoutineDraft> {
  /// The id of the routine being edited, or null while making a new one.
  String? _editingId;

  /// What the draft looked like when the editor opened; the draft is "dirty"
  /// (has unsaved changes) when it differs.
  RoutineDraft _baseline = _emptyDraft;
  bool _saving = false;
  int _draftEpoch = 0;

  /// Returns [draft] with a fresh client-only card id on any card lacking one.
  static RoutineDraft withCardIds(RoutineDraft draft) {
    if (draft.exercises.every((e) => e.cardId != null)) return draft;
    return RoutineDraft(
      name: draft.name,
      notes: draft.notes,
      exercises: [
        for (final e in draft.exercises)
          e.cardId != null
              ? e
              : e.copyWith(cardId: RoutineExerciseDraft.nextCardId()),
      ],
    );
  }

  /// Returns [draft] with all superset groups normalized (no singles, no
  /// split groups, numbered 1, 2, ... in order).
  static RoutineDraft withNormalizedSupersets(RoutineDraft draft) {
    final current = [for (final e in draft.exercises) e.supersetGroup];
    final normalized = normalizeSupersetGroups(current);
    var changed = false;
    for (var i = 0; i < current.length; i++) {
      if (current[i] != normalized[i]) {
        changed = true;
        break;
      }
    }
    if (!changed) return draft;
    return RoutineDraft(
      name: draft.name,
      notes: draft.notes,
      exercises: [
        for (var i = 0; i < draft.exercises.length; i++)
          draft.exercises[i].withSupersetGroup(normalized[i]),
      ],
    );
  }

  @override
  set state(RoutineDraft value) {
    super.state = withNormalizedSupersets(withCardIds(value));
  }

  @override
  RoutineDraft build() {
    _editingId = null;
    _baseline = _emptyDraft;
    _saving = false;
    _draftEpoch++;
    return _emptyDraft;
  }

  String? get editingId => _editingId;

  /// True when the draft differs from how it was when the editor opened.
  bool get isDirty => state != _baseline;

  /// Starts an empty draft for a new routine.
  void startNew() {
    _editingId = null;
    _baseline = _emptyDraft;
    _draftEpoch++;
    state = _emptyDraft;
  }

  /// Loads [routine] into the draft for editing.
  void loadForEdit(Routine routine) {
    final draft = withNormalizedSupersets(routine.toDraft());
    _editingId = routine.id;
    _baseline = draft;
    _draftEpoch++;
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

  AddExerciseStatus addExercise(Exercise exercise) {
    if (state.exercises.any((e) => e.exerciseId == exercise.id)) {
      return AddExerciseStatus.duplicate;
    }
    final nextOrder = state.exercises.length + 1;
    final newExercise = RoutineExerciseDraft(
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
    return AddExerciseStatus.added;
  }

  /// Links the card with [cardId] to the card immediately below it.
  /// Returns true when the superset links changed.
  bool linkWithNext(int cardId) {
    final index = state.exercises.indexWhere((e) => e.cardId == cardId);
    if (index < 0 || index >= state.exercises.length - 1) return false;
    final current = [for (final e in state.exercises) e.supersetGroup];
    final next = linkSupersetGap(current, index);
    return _applyGroupsIfChanged(current, next);
  }

  /// Unlinks the card with [cardId] from the card immediately below it.
  /// Returns true when the superset links changed.
  bool unlinkFromNext(int cardId) {
    final index = state.exercises.indexWhere((e) => e.cardId == cardId);
    if (index < 0 || index >= state.exercises.length - 1) return false;
    final current = [for (final e in state.exercises) e.supersetGroup];
    final next = unlinkSupersetGap(current, index);
    return _applyGroupsIfChanged(current, next);
  }

  bool _applyGroupsIfChanged(List<int?> current, List<int?> next) {
    var changed = false;
    for (var i = 0; i < current.length; i++) {
      if (current[i] != next[i]) {
        changed = true;
        break;
      }
    }
    if (!changed) return false;
    state = RoutineDraft(
      name: state.name,
      notes: state.notes,
      exercises: [
        for (var i = 0; i < state.exercises.length; i++)
          state.exercises[i].withSupersetGroup(next[i]),
      ],
    );
    return true;
  }

  /// Replaces only the exercise identity on the card with [cardId], keeping
  /// position, targets, and any invalid typed text. Refuses any replacement
  /// that is already in the routine (including the card's current exercise).
  ({ReplaceExerciseStatus status, ExerciseChange? change}) replaceExercise(
    int cardId,
    Exercise replacement,
  ) {
    final index = state.exercises.indexWhere((e) => e.cardId == cardId);
    if (index < 0) {
      return (status: ReplaceExerciseStatus.missing, change: null);
    }

    if (state.exercises.any((e) => e.exerciseId == replacement.id)) {
      return (status: ReplaceExerciseStatus.duplicate, change: null);
    }

    final current = state.exercises[index];
    final change = ExerciseChange(
      previous: current,
      newExerciseId: replacement.id,
    );
    final list = List<RoutineExerciseDraft>.from(state.exercises);
    list[index] = current.withExercise(
      exerciseId: replacement.id,
      name: replacement.name,
      muscleGroup: replacement.muscleGroup,
    );
    state = RoutineDraft(name: state.name, notes: state.notes, exercises: list);
    return (status: ReplaceExerciseStatus.replaced, change: change);
  }

  /// Undoes a previous [ExerciseChange], keeping any target edits made since.
  /// Returns without changing state if the card was removed, no longer holds
  /// the exercise it was changed to, or the previous exercise is now elsewhere
  /// in the routine.
  UndoExerciseChangeStatus undoExerciseChange(ExerciseChange change) {
    final cardId = change.previous.cardId;
    if (cardId == null) return UndoExerciseChangeStatus.missing;
    final index = state.exercises.indexWhere((e) => e.cardId == cardId);
    if (index < 0) return UndoExerciseChangeStatus.missing;
    if (state.exercises[index].exerciseId != change.newExerciseId) {
      return UndoExerciseChangeStatus.missing;
    }

    for (var i = 0; i < state.exercises.length; i++) {
      if (i != index &&
          state.exercises[i].exerciseId == change.previous.exerciseId) {
        return UndoExerciseChangeStatus.duplicate;
      }
    }

    final list = List<RoutineExerciseDraft>.from(state.exercises);
    list[index] = list[index].withExercise(
      exerciseId: change.previous.exerciseId,
      name: change.previous.name,
      muscleGroup: change.previous.muscleGroup,
    );
    state = RoutineDraft(name: state.name, notes: state.notes, exercises: list);
    return UndoExerciseChangeStatus.undone;
  }

  /// Removes the exercise at [index] and returns a [RemovedExercise] token so
  /// Undo can restore it and its neighbouring links safely.
  RemovedExercise? removeCardAt(int index) {
    if (index < 0 || index >= state.exercises.length) return null;
    final current = state.exercises;
    final removed = current[index];
    final prev = index > 0 ? current[index - 1] : null;
    final next = index < current.length - 1 ? current[index + 1] : null;
    final linkedToPrev =
        prev != null &&
        removed.supersetGroup != null &&
        prev.supersetGroup == removed.supersetGroup;
    final linkedToNext =
        next != null &&
        removed.supersetGroup != null &&
        next.supersetGroup == removed.supersetGroup;
    var otherSameCount = 0;
    for (var i = 0; i < current.length; i++) {
      if (i != index && current[i].exerciseId == removed.exerciseId) {
        otherSameCount++;
      }
    }

    final list = List<RoutineExerciseDraft>.from(current)..removeAt(index);
    final reordered = [
      for (int i = 0; i < list.length; i++) list[i].copyWith(sortOrder: i + 1),
    ];
    state = RoutineDraft(
      name: state.name,
      notes: state.notes,
      exercises: reordered,
    );
    return RemovedExercise(
      exercise: removed,
      index: index,
      prevCardId: prev?.cardId,
      nextCardId: next?.cardId,
      linkedToPrev: linkedToPrev,
      linkedToNext: linkedToNext,
      otherCountOfSameExercise: otherSameCount,
      draftEpoch: _draftEpoch,
    );
  }

  /// Restores a previously removed exercise if it belongs to the active draft
  /// and would not introduce a new duplicate. Relinks directly adjacent
  /// neighbours that were linked at removal time.
  UndoRemoveStatus undoRemove(RemovedExercise removed) {
    if (removed.draftEpoch != _draftEpoch) return UndoRemoveStatus.stale;
    if (removed.exercise.cardId != null &&
        state.exercises.any((e) => e.cardId == removed.exercise.cardId)) {
      return UndoRemoveStatus.stale;
    }

    final currentSameCount = state.exercises
        .where((e) => e.exerciseId == removed.exercise.exerciseId)
        .length;
    if (currentSameCount > removed.otherCountOfSameExercise) {
      return UndoRemoveStatus.duplicate;
    }

    final list = List<RoutineExerciseDraft>.from(state.exercises);
    final insertIdx = removed.index.clamp(0, list.length);
    list.insert(insertIdx, removed.exercise.withSupersetGroup(null));

    var groups = normalizeSupersetGroups([
      for (final e in list) e.supersetGroup,
    ]);
    if (removed.linkedToPrev &&
        insertIdx > 0 &&
        list[insertIdx - 1].cardId == removed.prevCardId) {
      groups = linkSupersetGap(groups, insertIdx - 1);
    }
    if (removed.linkedToNext &&
        insertIdx < list.length - 1 &&
        list[insertIdx + 1].cardId == removed.nextCardId) {
      groups = linkSupersetGap(groups, insertIdx);
    }

    final restored = [
      for (var i = 0; i < list.length; i++)
        list[i].copyWith(sortOrder: i + 1).withSupersetGroup(groups[i]),
    ];
    state = RoutineDraft(
      name: state.name,
      notes: state.notes,
      exercises: restored,
    );
    return UndoRemoveStatus.undone;
  }

  /// Removes the exercise at [index] and returns it (so the screen can offer
  /// Undo), or null when there is nothing at that index.
  RoutineExerciseDraft? removeAt(int index) => removeCardAt(index)?.exercise;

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
