import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'routine_list_controller.dart';
import 'routine_models.dart';
import 'routine_repository.dart';

class RoutineEditorController extends Notifier<RoutineDraft> {
  @override
  RoutineDraft build() {
    return const RoutineDraft(name: '', exercises: []);
  }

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

  Future<Routine> save() async {
    if (state.name.trim().isEmpty || state.exercises.isEmpty) {
      throw StateError('Routine must have a name and at least one exercise');
    }
    final repo = ref.read(routineRepositoryProvider);
    final created = await repo.create(state);
    ref.invalidate(routineListControllerProvider);
    return created;
  }
}

final routineEditorControllerProvider =
    NotifierProvider<RoutineEditorController, RoutineDraft>(
      RoutineEditorController.new,
    );
