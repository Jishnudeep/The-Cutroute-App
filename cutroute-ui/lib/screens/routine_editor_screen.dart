import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/models/muscle_group.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/confirm_destructive.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_card.dart';
import '../core/widgets/kinetic_input.dart';
import '../features/routines/routine_editor_controller.dart';
import '../features/routines/routine_models.dart';
import '../features/routines/routine_list_controller.dart';
import '../features/routines/routine_repository.dart';
import '../features/routines/routine_validation.dart';

class RoutineEditorScreen extends ConsumerStatefulWidget {
  final String? routineId;

  const RoutineEditorScreen({super.key, this.routineId});

  @override
  ConsumerState<RoutineEditorScreen> createState() =>
      _RoutineEditorScreenState();
}

class _RoutineEditorScreenState extends ConsumerState<RoutineEditorScreen> {
  final _nameController = TextEditingController();
  final _notesController = TextEditingController();
  bool _isSaving = false;
  String? _errorMessage;

  /// Set once the screen is on its way out (saved, or changes discarded). The
  /// draft is cleared at that point, so the screen keeps showing what it had
  /// until it is gone instead of flashing an empty form.
  bool _closing = false;
  RoutineDraft _shown = const RoutineDraft(name: '');

  @override
  void initState() {
    super.initState();
    final draft = ref.read(routineEditorControllerProvider);
    _nameController.text = draft.name;
    _notesController.text = draft.notes ?? '';
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncWithRoute());
  }

  /// The Edit button loads the routine before opening this screen. If the
  /// screen was opened for a routine that is not loaded (a direct link), load
  /// it from the routine list now.
  void _syncWithRoute() {
    final id = widget.routineId;
    if (!mounted || id == null) return;
    final notifier = ref.read(routineEditorControllerProvider.notifier);
    if (notifier.editingId == id) return;
    final routines = ref.read(routineListControllerProvider).value ?? const [];
    final matches = routines.where((r) => r.id == id);
    if (matches.isEmpty) {
      setState(
        () => _errorMessage =
            "Couldn't find this routine. Go back and try again.",
      );
      return;
    }
    notifier.loadForEdit(matches.first);
    final draft = ref.read(routineEditorControllerProvider);
    _nameController.text = draft.name;
    _notesController.text = draft.notes ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      await ref.read(routineEditorControllerProvider.notifier).save();
      if (mounted) {
        setState(() => _closing = true);
        context.pop();
      }
    } catch (e) {
      debugPrint('Save routine failed: $e');
      if (mounted) {
        setState(() {
          _errorMessage = e is StateError ? e.message : userMessageFor(e);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Future<void> _showExercisePicker() async {
    final selectedExercise = await showModalBottomSheet<Exercise>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => const _ExercisePickerSheet(),
    );

    if (selectedExercise != null) {
      ref
          .read(routineEditorControllerProvider.notifier)
          .addExercise(selectedExercise);
    }
  }

  /// Removes at once, then offers Undo, which puts the exercise back in the
  /// same position with the same targets.
  void _removeExercise(int index) {
    final notifier = ref.read(routineEditorControllerProvider.notifier);
    final removed = notifier.removeAt(index);
    if (removed == null) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('Removed ${removed.name ?? 'exercise'}'),
        duration: const Duration(seconds: 6),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => notifier.insertAt(index, removed),
        ),
      ),
    );
  }

  String? _saveDisabledReason(RoutineDraft draft) {
    final missingName = draft.name.trim().isEmpty;
    final missingExercises = draft.exercises.isEmpty;
    if (missingName && missingExercises) {
      return 'Add a name and at least one exercise to save.';
    }
    if (missingName) return 'Add a routine name to save.';
    if (missingExercises) return 'Add at least one exercise to save.';
    if (draft.name.trim().length > RoutineLimits.maxNameLength) {
      return 'Use ${RoutineLimits.maxNameLength} characters or fewer for the name.';
    }
    if ((draft.notes ?? '').length > RoutineLimits.maxNotesLength) {
      return 'Use ${RoutineLimits.maxNotesLength} characters or fewer for the notes.';
    }
    if (draft.hasInvalidInput) {
      return 'Fix the numbers that have a message under them to save.';
    }
    return null;
  }

  /// Back (system or on screen) with unsaved changes asks before leaving.
  Future<void> _onPopInvoked(bool didPop) async {
    if (didPop || _isSaving) return;
    final discard = await confirmDestructive(
      context,
      title: 'Discard changes?',
      message: 'Your changes to this routine have not been saved.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
    );
    if (!discard || !mounted) return;
    setState(() => _closing = true);
    ref.read(routineEditorControllerProvider.notifier).reset();
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final live = ref.watch(routineEditorControllerProvider);
    if (!_closing) _shown = live;
    final draft = _shown;
    final saveDisabledReason = _saveDisabledReason(draft);
    final isDirty =
        !_closing && ref.read(routineEditorControllerProvider.notifier).isDirty;

    return PopScope<Object?>(
      canPop: _closing || !isDirty,
      onPopInvokedWithResult: (didPop, _) => _onPopInvoked(didPop),
      child: _buildScaffold(context, draft, saveDisabledReason),
    );
  }

  Widget _buildScaffold(
    BuildContext context,
    RoutineDraft draft,
    String? saveDisabledReason,
  ) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.routineId != null ? 'Edit Routine' : 'New Routine',
          style: AppTypography.titleLarge.copyWith(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_errorMessage != null) ...[
                ErrorBanner(_errorMessage!),
                const SizedBox(height: 16),
              ],
              KineticInput(
                label: 'Routine Name',
                hintText: 'e.g., Upper Body Hypertrophy',
                controller: _nameController,
                onChanged: (val) => ref
                    .read(routineEditorControllerProvider.notifier)
                    .setName(val),
              ),
              const SizedBox(height: 16),
              KineticInput(
                label: 'Notes (Optional)',
                hintText: 'e.g., Warm up with band dislocates',
                controller: _notesController,
                onChanged: (val) => ref
                    .read(routineEditorControllerProvider.notifier)
                    .setNotes(val.isEmpty ? null : val),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      'EXERCISES (${draft.exercises.length})',
                      style: AppTypography.labelSmall.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.5,
                      ),
                    ),
                    // While the list is empty, the empty state below has the button.
                    if (draft.exercises.isNotEmpty)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: _showExercisePicker,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add Exercise'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (draft.exercises.isEmpty)
                KineticCard(
                  padding: const EdgeInsets.symmetric(
                    vertical: 40,
                    horizontal: 24,
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.fitness_center_outlined,
                          color: AppColors.primary,
                          size: 32,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No exercises added yet',
                        style: AppTypography.titleMedium.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Add your first exercise to build this routine.',
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.black,
                          minimumSize: const Size(48, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _showExercisePicker,
                        icon: const Icon(Icons.add),
                        label: const Text('Add Exercise'),
                      ),
                    ],
                  ),
                )
              else
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: draft.exercises.length,
                  // ignore: deprecated_member_use
                  onReorder: (oldIndex, newIndex) {
                    if (oldIndex < newIndex) newIndex -= 1;
                    ref
                        .read(routineEditorControllerProvider.notifier)
                        .reorder(oldIndex, newIndex);
                  },
                  itemBuilder: (context, index) {
                    final item = draft.exercises[index];
                    return _RoutineExerciseItemCard(
                      key: ValueKey(item.exerciseId + index.toString()),
                      index: index,
                      exercise: item,
                      onDelete: () => _removeExercise(index),
                      onFieldChanged: (field, text) => ref
                          .read(routineEditorControllerProvider.notifier)
                          .setTargetText(index, field, text),
                    );
                  },
                ),
              const SizedBox(height: 32),
              if (saveDisabledReason != null) ...[
                Text(
                  saveDisabledReason,
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              KineticButton(
                text: _isSaving ? 'Saving...' : 'Save Routine',
                isLoading: _isSaving,
                onPressed: saveDisabledReason != null ? null : _handleSave,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoutineExerciseItemCard extends StatelessWidget {
  final int index;
  final RoutineExerciseDraft exercise;
  final VoidCallback onDelete;
  final void Function(RoutineNumberField field, String text) onFieldChanged;

  const _RoutineExerciseItemCard({
    super.key,
    required this.index,
    required this.exercise,
    required this.onDelete,
    required this.onFieldChanged,
  });

  /// What a field shows: what was typed if it could not be used, otherwise
  /// the saved number.
  String _textFor(RoutineNumberField field, String saved) =>
      exercise.invalidInput[field] ?? saved;

  String? _errorFor(RoutineNumberField field) =>
      exercise.invalidInput.containsKey(field) ? field.errorMessage : null;

  String _weightText() {
    final kg = exercise.startWeightKg ?? 0;
    return kg == kg.roundToDouble() && kg == 0 ? '0' : kg.toString();
  }

  @override
  Widget build(BuildContext context) {
    return KineticCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${index + 1}.',
                style: AppTypography.titleMedium.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      exercise.name ?? 'Exercise',
                      style: AppTypography.titleMedium.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (exercise.muscleGroup != null)
                      Text(
                        exercise.muscleGroup!.label,
                        style: AppTypography.labelSmall.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(
                  Icons.delete_outline,
                  color: AppColors.error,
                  size: 20,
                ),
                tooltip: 'Remove exercise',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: onDelete,
              ),
              ReorderableDragStartListener(
                index: index,
                child: const Tooltip(
                  message: 'Reorder',
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: Icon(
                        Icons.drag_handle,
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _NumberField(
                  label: 'Sets',
                  accessibleName: 'Sets for ${exercise.name ?? 'exercise'}',
                  initialValue: _textFor(
                    RoutineNumberField.sets,
                    exercise.targetSets.toString(),
                  ),
                  errorText: _errorFor(RoutineNumberField.sets),
                  digitsOnly: true,
                  onChanged: (val) =>
                      onFieldChanged(RoutineNumberField.sets, val),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _NumberField(
                  label: 'Min Reps',
                  accessibleName:
                      'Minimum reps for ${exercise.name ?? 'exercise'}',
                  initialValue: _textFor(
                    RoutineNumberField.repsMin,
                    (exercise.targetRepsMin ?? 8).toString(),
                  ),
                  errorText: _errorFor(RoutineNumberField.repsMin),
                  digitsOnly: true,
                  onChanged: (val) =>
                      onFieldChanged(RoutineNumberField.repsMin, val),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _NumberField(
                  label: 'Max Reps',
                  accessibleName:
                      'Maximum reps for ${exercise.name ?? 'exercise'}',
                  initialValue: _textFor(
                    RoutineNumberField.repsMax,
                    (exercise.targetRepsMax ?? 12).toString(),
                  ),
                  errorText: _errorFor(RoutineNumberField.repsMax),
                  digitsOnly: true,
                  onChanged: (val) =>
                      onFieldChanged(RoutineNumberField.repsMax, val),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _NumberField(
                  label: 'Start (kg)',
                  accessibleName:
                      'Starting weight in kilograms for ${exercise.name ?? 'exercise'}',
                  initialValue: _textFor(
                    RoutineNumberField.startWeight,
                    _weightText(),
                  ),
                  errorText: _errorFor(RoutineNumberField.startWeight),
                  digitsOnly: false,
                  onChanged: (val) =>
                      onFieldChanged(RoutineNumberField.startWeight, val),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NumberField extends StatelessWidget {
  final String label;
  final String accessibleName;
  final String initialValue;
  final String? errorText;
  final bool digitsOnly;
  final ValueChanged<String> onChanged;

  const _NumberField({
    required this.label,
    required this.accessibleName,
    required this.initialValue,
    required this.errorText,
    required this.digitsOnly,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The visible label is read as part of the field (see below), not
        // twice.
        ExcludeSemantics(
          child: Text(
            label,
            style: AppTypography.labelSmall.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Semantics(
          label: accessibleName,
          child: TextFormField(
            initialValue: initialValue,
            keyboardType: digitsOnly
                ? TextInputType.number
                : const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: digitsOnly
                ? [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(3),
                  ]
                : [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    LengthLimitingTextInputFormatter(7),
                  ],
            textAlign: TextAlign.center,
            style: AppTypography.bodyMedium,
            decoration: InputDecoration(
              constraints: const BoxConstraints(minHeight: 48),
              errorText: errorText,
              errorMaxLines: 3,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              filled: true,
              fillColor: AppColors.surfaceContainerHighest,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(
                  color: AppColors.outline,
                  width: 1,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(
                  color: AppColors.outline,
                  width: 1,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(
                  color: AppColors.primary,
                  width: 1.5,
                ),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(
                  color: AppColors.error,
                  width: 1.5,
                ),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.error, width: 2),
              ),
            ),
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _ExercisePickerSheet extends ConsumerStatefulWidget {
  const _ExercisePickerSheet();

  @override
  ConsumerState<_ExercisePickerSheet> createState() =>
      _ExercisePickerSheetState();
}

class _ExercisePickerSheetState extends ConsumerState<_ExercisePickerSheet> {
  final _searchController = TextEditingController();
  List<Exercise> _results = [];
  bool _isLoading = false;
  String? _searchError;
  String? _createError;
  int _searchSeq = 0;
  bool _isCreatingCustom = false;
  MuscleGroup? _selectedGroup;

  @override
  void initState() {
    super.initState();
    _performSearch('');
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _performSearch(String q) async {
    final seq = ++_searchSeq;
    setState(() {
      _isLoading = true;
      _searchError = null;
    });
    try {
      final results = await ref
          .read(routineRepositoryProvider)
          .searchExercises(q);
      if (mounted && seq == _searchSeq) {
        setState(() {
          _results = results;
          _searchError = null;
        });
      }
    } catch (e) {
      debugPrint('Exercise search failed: $e');
      if (mounted && seq == _searchSeq) {
        setState(() {
          _results = [];
          _searchError = userMessageFor(e);
        });
      }
    } finally {
      if (mounted && seq == _searchSeq) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _createAndReturnExercise(String name) async {
    if (_selectedGroup == null) return;
    setState(() {
      _isLoading = true;
      _createError = null;
    });
    try {
      final created = await ref
          .read(routineRepositoryProvider)
          .createExercise(name, _selectedGroup!);
      if (mounted) {
        Navigator.of(context).pop(created);
      }
    } catch (e) {
      debugPrint('Create exercise failed: $e');
      if (mounted) {
        setState(() {
          _createError = userMessageFor(e);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.trim();
    final hasExactMatch = _results.any(
      (e) => e.name.toLowerCase() == query.toLowerCase(),
    );

    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.5,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 16,
              bottom: MediaQuery.of(context).viewInsets.bottom + 16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.onSurfaceVariant.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _isCreatingCustom ? 'Select Muscle Group' : 'Add Exercise',
                  style: AppTypography.titleLarge.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                if (!_isCreatingCustom) ...[
                  Semantics(
                    label: 'Search or type an exercise name',
                    child: TextField(
                      controller: _searchController,
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: 'Search or type exercise name...',
                        prefixIcon: const Icon(Icons.search),
                        filled: true,
                        fillColor: AppColors.surfaceContainerHigh,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(
                            color: AppColors.outline,
                            width: 1,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(
                            color: AppColors.outline,
                            width: 1,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(
                            color: AppColors.primary,
                            width: 1.5,
                          ),
                        ),
                      ),
                      onChanged: (val) => _performSearch(val),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: _isLoading
                        ? const Center(child: CircularProgressIndicator())
                        : _searchError != null
                        ? Center(
                            child: SingleChildScrollView(
                              child: KineticCard(
                                child: Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Semantics(
                                        liveRegion: true,
                                        child: Text(
                                          _searchError!,
                                          style: AppTypography.bodyMedium
                                              .copyWith(color: AppColors.error),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.primary,
                                          foregroundColor: Colors.black,
                                          minimumSize: const Size(48, 48),
                                        ),
                                        onPressed: () => _performSearch(
                                          _searchController.text,
                                        ),
                                        child: const Text('Try again'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          )
                        : _results.isEmpty && query.isEmpty
                        ? Center(
                            child: Text(
                              'No exercises found',
                              style: AppTypography.bodyMedium.copyWith(
                                color: AppColors.onSurfaceVariant,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          )
                        : ListView(
                            controller: scrollController,
                            children: [
                              if (query.isNotEmpty && !hasExactMatch)
                                ListTile(
                                  leading: Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(
                                        alpha: 0.1,
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.add,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  title: Text("Create '$query'"),
                                  subtitle: const Text(
                                    'Add new custom exercise',
                                  ),
                                  onTap: () {
                                    setState(() {
                                      _isCreatingCustom = true;
                                      _createError = null;
                                    });
                                  },
                                ),
                              if (_results.isEmpty && query.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 24,
                                    horizontal: 16,
                                  ),
                                  child: Text(
                                    'No matching exercises found',
                                    style: AppTypography.bodyMedium.copyWith(
                                      color: AppColors.onSurfaceVariant,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ..._results.map(
                                (exercise) => ListTile(
                                  leading: Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(
                                      Icons.fitness_center,
                                      size: 20,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  title: Text(exercise.name),
                                  subtitle: Text(exercise.muscleGroup.label),
                                  onTap: () =>
                                      Navigator.of(context).pop(exercise),
                                ),
                              ),
                            ],
                          ),
                  ),
                ] else ...[
                  if (_createError != null) ...[
                    ErrorBanner(_createError!),
                    const SizedBox(height: 12),
                  ],
                  // The prompt scrolls with the choices so large text cannot
                  // push the Back and Confirm buttons off the sheet.
                  Expanded(
                    child: SingleChildScrollView(
                      controller: scrollController,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            "Choose target muscle group for '$query':",
                            style: AppTypography.bodyMedium,
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: MuscleGroup.values.map((group) {
                              final isSelected = _selectedGroup == group;
                              return ChoiceChip(
                                label: Text(group.label),
                                selected: isSelected,
                                selectedColor: AppColors.primary,
                                checkmarkColor: AppColors.onPrimary,
                                labelStyle: AppTypography.labelLarge.copyWith(
                                  color: isSelected
                                      ? AppColors.onPrimary
                                      : AppColors.onSurfaceVariant,
                                ),
                                onSelected: (selected) {
                                  setState(() {
                                    _selectedGroup = selected ? group : null;
                                  });
                                },
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed: () {
                            setState(() {
                              _isCreatingCustom = false;
                              _createError = null;
                            });
                          },
                          child: const Text('Back'),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.black,
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed: _selectedGroup == null || _isLoading
                              ? null
                              : () => _createAndReturnExercise(query),
                          child: _isLoading
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Confirm'),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
