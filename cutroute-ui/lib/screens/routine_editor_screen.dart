import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/models/muscle_group.dart';
import '../core/theme/orange_theme.dart';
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
import '../features/routines/superset_logic.dart';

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
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>?
  _changeSnackBarController;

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
        _closeChangeSnackBar();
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
    final existingIds = ref
        .read(routineEditorControllerProvider)
        .exercises
        .map((e) => e.exerciseId)
        .toSet();
    final selectedExercise = await showOrangeModalBottomSheet<Exercise>(
      context: context,
      isScrollControlled: true,
      builder: (context) =>
          _ExercisePickerSheet(disabledExerciseIds: existingIds),
    );

    if (!mounted || selectedExercise == null) return;
    final status = ref
        .read(routineEditorControllerProvider.notifier)
        .addExercise(selectedExercise);
    if (status == AddExerciseStatus.duplicate) {
      final messenger = ScaffoldMessenger.of(context);
      _changeSnackBarController = null;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text('${selectedExercise.name} is already in this routine'),
          duration: const Duration(seconds: 6),
        ),
      );
    }
  }

  void _closeChangeSnackBar() {
    final controller = _changeSnackBarController;
    _changeSnackBarController = null;
    controller?.close();
  }

  Future<void> _showChangeExercisePicker(int cardId) async {
    final existingIds = ref
        .read(routineEditorControllerProvider)
        .exercises
        .map((e) => e.exerciseId)
        .toSet();
    final selectedExercise = await showOrangeModalBottomSheet<Exercise>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _ExercisePickerSheet(
        title: 'Change exercise',
        disabledExerciseIds: existingIds,
      ),
    );
    if (!mounted || selectedExercise == null) return;

    final notifier = ref.read(routineEditorControllerProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final result = notifier.replaceExercise(cardId, selectedExercise);
    if (result.status == ReplaceExerciseStatus.duplicate) {
      _changeSnackBarController = null;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text('${selectedExercise.name} is already in this routine'),
          duration: const Duration(seconds: 6),
        ),
      );
      return;
    }
    final change = result.change;
    if (result.status != ReplaceExerciseStatus.replaced || change == null) {
      return;
    }
    _changeSnackBarController = null;
    messenger.hideCurrentSnackBar();
    final controller = messenger.showSnackBar(
      SnackBar(
        content: Text('Changed to ${selectedExercise.name}'),
        duration: const Duration(seconds: 6),
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            if (!mounted) return;
            final undoStatus = notifier.undoExerciseChange(change);
            if (undoStatus == UndoExerciseChangeStatus.duplicate) {
              _changeSnackBarController = null;
              messenger.hideCurrentSnackBar();
              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    '${change.previous.name ?? 'That exercise'} is already in this routine',
                  ),
                  duration: const Duration(seconds: 6),
                ),
              );
            }
          },
        ),
      ),
    );
    _changeSnackBarController = controller;
    controller.closed.then((_) {
      if (identical(_changeSnackBarController, controller)) {
        _changeSnackBarController = null;
      }
    });
  }

  /// Removes at once, then offers Undo, which puts the exercise back in the
  /// same position with the same targets and neighbouring superset links.
  void _removeExercise(int index) {
    final notifier = ref.read(routineEditorControllerProvider.notifier);
    final removed = notifier.removeCardAt(index);
    if (removed == null) return;
    final messenger = ScaffoldMessenger.of(context);
    _changeSnackBarController = null;
    messenger.hideCurrentSnackBar();
    final controller = messenger.showSnackBar(
      SnackBar(
        content: Text('Removed ${removed.exercise.name ?? 'exercise'}'),
        duration: const Duration(seconds: 6),
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            if (!mounted) return;
            final status = notifier.undoRemove(removed);
            if (status == UndoRemoveStatus.duplicate) {
              _changeSnackBarController = null;
              messenger.hideCurrentSnackBar();
              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    '${removed.exercise.name ?? 'That exercise'} is already in this routine',
                  ),
                  duration: const Duration(seconds: 6),
                ),
              );
            }
          },
        ),
      ),
    );
    _changeSnackBarController = controller;
    controller.closed.then((_) {
      if (identical(_changeSnackBarController, controller)) {
        _changeSnackBarController = null;
      }
    });
  }

  void _toggleSupersetLink({
    required int cardId,
    required String upperName,
    required String lowerName,
    required bool currentlyLinked,
  }) {
    final notifier = ref.read(routineEditorControllerProvider.notifier);
    final changed = currentlyLinked
        ? notifier.unlinkFromNext(cardId)
        : notifier.linkWithNext(cardId);
    if (!changed || !mounted) return;
    final message = currentlyLinked
        ? '$upperName and $lowerName are no longer linked'
        : '$upperName and $lowerName are now a superset';
    SemanticsService.sendAnnouncement(
      View.of(context),
      message,
      Directionality.of(context),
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
    if (didPop) {
      _closeChangeSnackBar();
      return;
    }
    if (_isSaving) return;
    final discard = await confirmDestructive(
      context,
      title: 'Discard changes?',
      message: 'Your changes to this routine have not been saved.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
    );
    if (!discard || !mounted) return;
    _closeChangeSnackBar();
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
        scrolledUnderElevation: 0,
        title: Text(
          widget.routineId != null ? 'Edit routine' : 'New routine',
          style: OrangeTypography.screenTitle,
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
                label: 'Routine name',
                hintText: 'e.g., Upper body hypertrophy',
                controller: _nameController,
                onChanged: (val) => ref
                    .read(routineEditorControllerProvider.notifier)
                    .setName(val),
              ),
              const SizedBox(height: 16),
              KineticInput(
                label: 'Notes (optional)',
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
                      'Exercises (${draft.exercises.length})',
                      style: OrangeTypography.cardTitle,
                    ),
                    // While the list is empty, the empty state below has the button.
                    if (draft.exercises.isNotEmpty)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: _showExercisePicker,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add exercise'),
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
                          color: OrangeColors.accent.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.fitness_center_outlined,
                          color: OrangeColors.accent,
                          size: 32,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No exercises added yet',
                        style: OrangeTypography.cardTitle.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Add your first exercise to build this routine.',
                        style: OrangeTypography.cardSubtitle,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: OrangeColors.text,
                          side: const BorderSide(color: OrangeColors.outline),
                          minimumSize: const Size(48, 48),
                          shape: const StadiumBorder(),
                        ),
                        onPressed: _showExercisePicker,
                        icon: const Icon(Icons.add),
                        label: const Text('Add exercise'),
                      ),
                    ],
                  ),
                )
              else
                Builder(
                  builder: (context) {
                    final groups = [
                      for (final e in draft.exercises) e.supersetGroup,
                    ];
                    final labels = supersetLabels(groups);
                    return ReorderableListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: draft.exercises.length,
                      proxyDecorator: (child, index, animation) {
                        return _DragProxyScope(
                          child: Material(
                            color: Colors.transparent,
                            child: child,
                          ),
                        );
                      },
                      // ignore: deprecated_member_use
                      onReorder: (oldIndex, newIndex) {
                        if (oldIndex < newIndex) newIndex -= 1;
                        ref
                            .read(routineEditorControllerProvider.notifier)
                            .reorder(oldIndex, newIndex);
                      },
                      itemBuilder: (context, index) {
                        final item = draft.exercises[index];
                        final cardId = item.cardId!;
                        final label = labels[index];
                        final group = item.supersetGroup;
                        final linkedToPrev =
                            group != null &&
                            index > 0 &&
                            draft.exercises[index - 1].supersetGroup == group;
                        final nextItem = index < draft.exercises.length - 1
                            ? draft.exercises[index + 1]
                            : null;
                        final linkedToNext =
                            group != null &&
                            nextItem != null &&
                            nextItem.supersetGroup == group;
                        return _RoutineExerciseItemCard(
                          key: ValueKey(cardId),
                          index: index,
                          exercise: item,
                          supersetLabel: label,
                          linkedToPrev: linkedToPrev,
                          linkedToNext: linkedToNext,
                          nextExerciseName: nextItem?.name,
                          onToggleLinkWithNext: nextItem == null
                              ? null
                              : () => _toggleSupersetLink(
                                  cardId: cardId,
                                  upperName: item.name ?? 'Exercise',
                                  lowerName: nextItem.name ?? 'Exercise',
                                  currentlyLinked: linkedToNext,
                                ),
                          onChange: () => _showChangeExercisePicker(cardId),
                          onDelete: () => _removeExercise(index),
                          onFieldChanged: (field, text) => ref
                              .read(routineEditorControllerProvider.notifier)
                              .setTargetText(index, field, text),
                        );
                      },
                    );
                  },
                ),
              const SizedBox(height: 32),
              if (saveDisabledReason != null) ...[
                Text(
                  saveDisabledReason,
                  textAlign: TextAlign.center,
                  style: OrangeTypography.bodyMuted,
                ),
                const SizedBox(height: 12),
              ],
              KineticButton(
                text: _isSaving ? 'Saving...' : 'Save routine',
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

class _DragProxyScope extends InheritedWidget {
  const _DragProxyScope({required super.child});

  static bool isDragging(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_DragProxyScope>() != null;

  @override
  bool updateShouldNotify(covariant InheritedWidget oldWidget) => false;
}

class _RoutineExerciseItemCard extends StatelessWidget {
  final int index;
  final RoutineExerciseDraft exercise;
  final String? supersetLabel;
  final bool linkedToPrev;
  final bool linkedToNext;
  final String? nextExerciseName;
  final VoidCallback? onToggleLinkWithNext;
  final VoidCallback onChange;
  final VoidCallback onDelete;
  final void Function(RoutineNumberField field, String text) onFieldChanged;

  const _RoutineExerciseItemCard({
    super.key,
    required this.index,
    required this.exercise,
    this.supersetLabel,
    this.linkedToPrev = false,
    this.linkedToNext = false,
    this.nextExerciseName,
    this.onToggleLinkWithNext,
    required this.onChange,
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
    final isDragging = _DragProxyScope.isDragging(context);
    final isLinked = supersetLabel != null;
    final showBar = isLinked && !isDragging;
    final displayName = exercise.name ?? 'Exercise';
    final cardId = exercise.cardId;
    final cardRadius = showBar
        ? BorderRadius.only(
            topLeft: Radius.circular(linkedToPrev ? 0 : 16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(linkedToNext ? 0 : 16),
            bottomRight: const Radius.circular(16),
          )
        : BorderRadius.circular(16);

    final card = ClipRRect(
      borderRadius: cardRadius,
      child: Stack(
        children: [
          KineticCard(
            margin: EdgeInsets.zero,
            padding: showBar
                ? const EdgeInsets.fromLTRB(20, 16, 16, 16)
                : const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: OrangeColors.card,
              borderRadius: cardRadius,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      isLinked ? supersetLabel! : '${index + 1}.',
                      style: OrangeTypography.cardTitle.copyWith(
                        color: OrangeColors.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final muscleLabel = exercise.muscleGroup?.label;
                          final changeLabel = isLinked
                              ? 'Superset $supersetLabel, change $displayName'
                              : 'Change $displayName';
                          final subtitle = isLinked
                              ? (muscleLabel != null
                                    ? 'Superset · $muscleLabel'
                                    : 'Superset')
                              : muscleLabel;
                          return Semantics(
                            button: true,
                            label: changeLabel,
                            child: Tooltip(
                              message: changeLabel,
                              excludeFromSemantics: true,
                              child: InkWell(
                                onTap: onChange,
                                borderRadius: BorderRadius.circular(8),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 48,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                      horizontal: 2,
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        ExcludeSemantics(
                                          child: Text(
                                            displayName,
                                            style: OrangeTypography.cardTitle,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Row(
                                          children: [
                                            if (subtitle != null) ...[
                                              Flexible(
                                                child: Text(
                                                  subtitle,
                                                  style: OrangeTypography
                                                      .chartAxis,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                            ],
                                            const Icon(
                                              Icons.swap_horiz,
                                              size: 16,
                                              color: OrangeColors.accent,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.delete_outline,
                        color: OrangeColors.error,
                        size: 20,
                      ),
                      tooltip: 'Remove exercise',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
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
                              color: OrangeColors.textSecondary,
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
                        accessibleName: 'Sets for $displayName',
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
                        label: 'Min reps',
                        accessibleName: 'Minimum reps for $displayName',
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
                        label: 'Max reps',
                        accessibleName: 'Maximum reps for $displayName',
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
                            'Starting weight in kilograms for $displayName',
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
          ),
          if (showBar)
            Positioned(
              key: ValueKey('superset-bar-$cardId'),
              left: 0,
              top: 0,
              bottom: 0,
              width: 4,
              child: const ColoredBox(color: OrangeColors.accent),
            ),
        ],
      ),
    );

    if (onToggleLinkWithNext == null) {
      return card;
    }

    final nextName = nextExerciseName ?? 'Exercise';
    final gapLabel = linkedToNext
        ? 'Unlink $displayName and $nextName'
        : 'Link $displayName and $nextName as a superset';
    final gapColor = linkedToNext
        ? OrangeColors.accent
        : OrangeColors.textSecondary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        card,
        if (isDragging)
          const SizedBox(height: 12)
        else
          Stack(
            children: [
              if (linkedToNext)
                Positioned(
                  key: ValueKey('superset-gap-bar-$cardId'),
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 4,
                  child: const ColoredBox(color: OrangeColors.accent),
                ),
              Center(
                child: Semantics(
                  button: true,
                  label: gapLabel,
                  excludeSemantics: true,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: gapColor,
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                    ),
                    onPressed: onToggleLinkWithNext,
                    icon: Icon(
                      linkedToNext ? Icons.link_off : Icons.link,
                      size: 18,
                    ),
                    label: Text(linkedToNext ? 'Unlink' : 'Link as superset'),
                  ),
                ),
              ),
            ],
          ),
      ],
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
          child: Text(label, style: OrangeTypography.cardSubtitle),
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
            style: OrangeTypography.body.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            decoration: InputDecoration(
              constraints: const BoxConstraints(minHeight: 48),
              errorText: errorText,
              errorMaxLines: 3,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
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
  final String title;
  final Set<String> disabledExerciseIds;

  const _ExercisePickerSheet({
    this.title = 'Add exercise',
    this.disabledExerciseIds = const {},
  });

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
                      color: OrangeColors.divider,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _isCreatingCustom ? 'Select muscle group' : widget.title,
                  style: OrangeTypography.screenTitle.copyWith(fontSize: 20),
                ),
                const SizedBox(height: 16),
                if (!_isCreatingCustom) ...[
                  Semantics(
                    label: 'Search or type an exercise name',
                    child: TextField(
                      controller: _searchController,
                      autofocus: true,
                      decoration: const InputDecoration(
                        hintText: 'Search or type exercise name...',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (val) => _performSearch(val),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: _isLoading
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: OrangeColors.accent,
                            ),
                          )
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
                                          style: OrangeTypography.bodyMuted
                                              .copyWith(
                                                color: OrangeColors.error,
                                              ),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      FilledButton(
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
                              style: OrangeTypography.bodyMuted,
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
                                      color: OrangeColors.accent.withValues(
                                        alpha: 0.14,
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.add,
                                      color: OrangeColors.accent,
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
                                    style: OrangeTypography.bodyMuted,
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ..._results.map((exercise) {
                                final isDisabled = widget.disabledExerciseIds
                                    .contains(exercise.id);
                                const disabledStyle = TextStyle(
                                  color: OrangeColors.textSecondary,
                                );
                                return ListTile(
                                  enabled: !isDisabled,
                                  leading: Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: OrangeColors.raised,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      Icons.fitness_center,
                                      size: 20,
                                      color: isDisabled
                                          ? OrangeColors.textSecondary
                                          : OrangeColors.accent,
                                    ),
                                  ),
                                  title: Text(
                                    exercise.name,
                                    style: isDisabled ? disabledStyle : null,
                                  ),
                                  subtitle: isDisabled
                                      ? DefaultTextStyle.merge(
                                          style: disabledStyle,
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(exercise.muscleGroup.label),
                                              const Text(
                                                'Already in this routine',
                                              ),
                                            ],
                                          ),
                                        )
                                      : Text(exercise.muscleGroup.label),
                                  onTap: isDisabled
                                      ? null
                                      : () =>
                                            Navigator.of(context).pop(exercise),
                                );
                              }),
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
                            style: OrangeTypography.bodyMuted,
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
                                selectedColor: OrangeColors.accent,
                                backgroundColor: OrangeColors.raised,
                                checkmarkColor: OrangeColors.onAccent,
                                side: BorderSide(
                                  color: isSelected
                                      ? OrangeColors.accent
                                      : OrangeColors.outline,
                                ),
                                labelStyle: OrangeTypography.chip.copyWith(
                                  color: isSelected
                                      ? OrangeColors.onAccent
                                      : OrangeColors.text,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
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
                            foregroundColor: OrangeColors.textSecondary,
                          ),
                          onPressed: () {
                            setState(() {
                              _isCreatingCustom = false;
                              _createError = null;
                            });
                          },
                          child: const Text('Back'),
                        ),
                        FilledButton(
                          onPressed: _selectedGroup == null || _isLoading
                              ? null
                              : () => _createAndReturnExercise(query),
                          child: _isLoading
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: OrangeColors.onAccent,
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
