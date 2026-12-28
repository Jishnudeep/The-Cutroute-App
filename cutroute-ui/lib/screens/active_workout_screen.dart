import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/utils/pluralize.dart';
import '../core/widgets/confirm_destructive.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/metric_charts.dart';
import '../core/widgets/number_stepper.dart';
import '../features/lifts/lift_models.dart';
import '../features/lifts/lift_providers.dart';
import '../features/routines/routine_models.dart';
import '../features/routines/superset_logic.dart';
import '../features/workouts/active_workout_controller.dart';
import '../features/workouts/active_workout_logic.dart';
import '../features/workouts/dropset_logic.dart';
import '../features/workouts/rest_alert_hint.dart';
import '../features/workouts/set_edit_sheet.dart';
import '../features/workouts/workout_models.dart';
import 'workouts_routines_screen.dart' show workoutCalendarProvider;
import 'workout_overview_sheet.dart';

class ActiveWorkoutScreen extends ConsumerStatefulWidget {
  const ActiveWorkoutScreen({super.key});

  @override
  ConsumerState<ActiveWorkoutScreen> createState() =>
      _ActiveWorkoutScreenState();
}

class _ActiveWorkoutScreenState extends ConsumerState<ActiveWorkoutScreen> {
  final ScrollController _chipScrollController = ScrollController();
  Timer? _elapsedTimer;
  Duration _elapsed = Duration.zero;
  bool _redirectScheduled = false;
  int? _lastScrolledIndex;

  void _leaveScreen(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go('/workouts');
      }
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  void initState() {
    super.initState();
    _startElapsedTimer();
  }

  @override
  void dispose() {
    _elapsedTimer?.cancel();
    _chipScrollController.dispose();
    super.dispose();
  }

  void _startElapsedTimer() {
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final state = ref.read(activeWorkoutControllerProvider).value;
      if (state != null) {
        setState(() {
          _elapsed = DateTime.now().difference(state.session.startTime);
        });
      }
    });
  }

  String _formatElapsed(Duration d) {
    final safe = d.isNegative ? Duration.zero : d;
    final hours = safe.inHours;
    final minutes = safe.inMinutes.remainder(60);
    final seconds = safe.inSeconds.remainder(60);
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  void _scrollToCurrentChip(int index) {
    if (!mounted || !_chipScrollController.hasClients) return;
    const chipWidth = 50.0;
    final viewport = _chipScrollController.position.viewportDimension;
    final targetOffset = ((index * chipWidth) - (viewport - chipWidth) / 2)
        .clamp(0.0, _chipScrollController.position.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      _chipScrollController.jumpTo(targetOffset);
    } else {
      _chipScrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  void _scheduleScrollToChip(int index) {
    if (_lastScrolledIndex == index) return;
    _lastScrolledIndex = index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollToCurrentChip(index);
    });
  }

  void _showOverview(ActiveWorkoutState state) {
    showOrangeModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: false,
      builder: (ctx) => WorkoutOverviewSheet(
        exercises: state.exercises,
        currentIndex: state.currentIndex,
        onSelectExercise: (idx) {
          ref.read(activeWorkoutControllerProvider.notifier).jumpTo(idx);
          _scrollToCurrentChip(idx);
        },
      ),
    );
  }

  /// Editing a set leaves any drop setup first. A set with drops asks which
  /// part to change.
  Future<void> _openEditSetSheet(
    SetTableRowData row,
    String exerciseName,
  ) async {
    final main = row.loggedSet;
    if (main == null || main.id == null) return;
    final controller = ref.read(activeWorkoutControllerProvider.notifier);
    controller.cancelDrop();
    final current = ref.read(activeWorkoutControllerProvider).value;
    if (current == null || current.isLogging || current.isSavingSet) return;

    var part = main;
    if (row.dropSets.isNotEmpty) {
      final parts = [main, ...row.dropSets];
      final index = await showSetPartSheet(
        context: context,
        setNumber: row.setNumber,
        exerciseName: exerciseName,
        parts: parts,
      );
      if (index == null || !mounted) return;
      part = parts[index];
    }
    final isDrop = part.dropIndex > 0;
    await showSetEditSheet(
      context: context,
      setNumber: row.setNumber,
      exerciseName: exerciseName,
      initialWeightKg: part.weightKg,
      initialReps: part.reps,
      dropNumber: isDrop ? part.dropIndex : null,
      dropCount: isDrop ? 0 : row.dropSets.length,
      onSave: (weightKg, reps) =>
          controller.updateSet(part.clientId, weightKg, reps),
      onDelete: () => controller.deleteSet(part.clientId),
    );
  }

  void _openGraphs(String exerciseId, String exerciseName) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/lifts/$exerciseId', extra: exerciseName);
    }
  }

  void _showConfirmation(BuildContext context, ActiveWorkoutState state) {
    final totalLogged = state.exercises.fold<int>(
      0,
      (sum, e) => sum + countMainSets(e.logged),
    );

    showOrangeModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: false,
      builder: (sheetContext) => _EndWorkoutSheet(
        totalLogged: totalLogged,
        onFinished: (finishResult) {
          _redirectScheduled = true;
          ref.invalidate(workoutCalendarProvider);
          Navigator.of(sheetContext).pop();
          if (context.mounted) {
            // Replace this screen (not the whole stack), so back on the rating
            // screen returns to Workouts instead of leaving the app.
            context.pushReplacement('/workout-feedback', extra: finishResult);
          }
        },
        onDiscarded: () {
          _redirectScheduled = true;
          Navigator.of(sheetContext).pop();
          if (context.mounted) {
            context.go('/');
          }
        },
      ),
    );
  }

  /// System back on the workout: the workout is not thrown away, it stays open
  /// and can be resumed from Workouts. Ask first so a stray swipe does not
  /// drop you out of the middle of a set.
  Future<void> _confirmLeave() async {
    final leave = await showOrangeDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: OrangeColors.card,
        scrollable: true,
        title: Text('Leave this workout?', style: OrangeTypography.screenTitle),
        content: Text(
          'It stays open and you can resume it from Workouts.',
          style: OrangeTypography.body,
        ),
        actionsOverflowDirection: VerticalDirection.down,
        actionsOverflowButtonSpacing: 8,
        actions: [
          TextButton(
            autofocus: true,
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: OrangeColors.textSecondary,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Stay'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(48, 48),
              backgroundColor: OrangeColors.accent,
              foregroundColor: OrangeColors.onAccent,
              elevation: 0,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) _leaveScreen(context);
  }

  bool _isConnectionError(Object error) {
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.receiveTimeout) {
        return true;
      }
      final inner = error.error;
      if (inner is ApiException) {
        return inner.kind == ApiErrorKind.offline ||
            inner.kind == ApiErrorKind.timeout;
      }
      return false;
    }
    if (error is ApiException) {
      return error.kind == ApiErrorKind.offline ||
          error.kind == ApiErrorKind.timeout;
    }
    return false;
  }

  String _startErrorMessage(Object error) {
    return _isConnectionError(error)
        ? "Couldn't start your workout. Check your connection and try again."
        : "Couldn't start your workout. Please try again.";
  }

  @override
  Widget build(BuildContext context) {
    final asyncState = ref.watch(activeWorkoutControllerProvider);
    ref.listen<AsyncValue<ActiveWorkoutState?>>(
      activeWorkoutControllerProvider,
      (previous, next) {
        final nextState = next.value;
        if (nextState != null &&
            nextState.currentIndex != previous?.value?.currentIndex) {
          _scheduleScrollToChip(nextState.currentIndex);
        }
      },
    );

    return OrangeThemeScope(
      child: asyncState.when(
        loading: () => Scaffold(
          backgroundColor: OrangeColors.background,
          appBar: AppBar(
            backgroundColor: OrangeColors.background,
            elevation: 0,
            automaticallyImplyLeading: false,
            leading: IconButton(
              icon: const Icon(Icons.close, color: OrangeColors.text),
              tooltip: 'Close',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: () => _leaveScreen(context),
            ),
          ),
          body: const Center(
            child: CircularProgressIndicator(color: OrangeColors.accent),
          ),
        ),
        error: (err, _) => Scaffold(
          backgroundColor: OrangeColors.background,
          appBar: AppBar(
            backgroundColor: OrangeColors.background,
            elevation: 0,
            automaticallyImplyLeading: false,
            leading: IconButton(
              icon: const Icon(Icons.close, color: OrangeColors.text),
              tooltip: 'Close',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: () => _leaveScreen(context),
            ),
          ),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.error_outline,
                    size: 48,
                    color: OrangeColors.error,
                  ),
                  const SizedBox(height: 16),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _startErrorMessage(err),
                      textAlign: TextAlign.center,
                      style: OrangeTypography.bodyMuted.copyWith(
                        color: OrangeColors.error,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: OrangeColors.accent,
                      foregroundColor: OrangeColors.onAccent,
                      minimumSize: const Size.fromHeight(48),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => ref
                        .read(activeWorkoutControllerProvider.notifier)
                        .retry(),
                    child: const Text('Try again'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: OrangeColors.text,
                      minimumSize: const Size.fromHeight(48),
                      side: const BorderSide(color: OrangeColors.outline),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => _leaveScreen(context),
                    child: const Text('Back to workouts'),
                  ),
                ],
              ),
            ),
          ),
        ),
        data: (state) {
          if (state == null) {
            if (!_redirectScheduled) {
              _redirectScheduled = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  _leaveScreen(context);
                }
              });
            }
            return const Scaffold(backgroundColor: OrangeColors.background);
          }
          _redirectScheduled = false;
          _scheduleScrollToChip(state.currentIndex);

          return _buildActiveBody(context, state);
        },
      ),
    );
  }

  Widget _buildActiveBody(BuildContext context, ActiveWorkoutState state) {
    final currentProg = state.exercises[state.currentIndex];
    final exercise = currentProg.exercise;
    final labels = supersetLabels([
      for (final e in state.exercises) e.exercise.supersetGroup,
    ]);
    final currentSupersetLabel = labels[state.currentIndex];
    final historyAsync = ref.watch(liftHistoryProvider(exercise.exerciseId));
    final List<LiftHistoryPoint>? history =
        historyAsync.hasValue && !historyAsync.hasError
        ? historyAsync.value
        : null;
    final today = ref.watch(liftsClockProvider)();

    final screenHeight = MediaQuery.sizeOf(context).height;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final isShort = screenHeight < 700;
    final moveSteppersIntoScroll = textScale >= 1.6;

    final rows = buildSetTableRows(
      progress: currentProg,
      currentSet: state.currentSet,
      history: history,
      currentSessionId: state.session.id,
      dropTargetMainClientId: state.dropDraft?.mainClientId,
    );
    final volumeSummary = buildVolumeSummary(
      exerciseName: exercise.name,
      todaySets: currentProg.logged,
      history: history,
      today: today,
      currentSessionId: state.session.id,
    );
    final showVolume = shouldShowVolumeBlock(
      screenHeight: screenHeight,
      textScale: textScale,
      summary: volumeSummary,
    );

    final weightStepper = NumberStepper(
      label: 'Weight',
      value: state.weightKg,
      unit: 'kg',
      step: 2.5,
      min: 0,
      max: 1000,
      minusKey: const Key('stepper-weight-minus'),
      plusKey: const Key('stepper-weight-plus'),
      spokenUnit: 'kilograms',
      onOrangePanel: true,
      compact: isShort,
      onChanged: (val) {
        ref
            .read(activeWorkoutControllerProvider.notifier)
            .setWeight(val.toDouble());
      },
    );

    final repsStepper = NumberStepper(
      label: 'Reps',
      value: state.reps,
      unit: 'reps',
      step: 1,
      min: 0,
      max: 100,
      minusKey: const Key('stepper-reps-minus'),
      plusKey: const Key('stepper-reps-plus'),
      onOrangePanel: true,
      compact: isShort,
      onChanged: (val) {
        ref.read(activeWorkoutControllerProvider.notifier).setReps(val.toInt());
      },
    );

    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // While a drop is being set up, back is the same as Cancel.
        if (ref.read(activeWorkoutControllerProvider).value?.dropDraft !=
            null) {
          ref.read(activeWorkoutControllerProvider.notifier).cancelDrop();
        } else {
          _confirmLeave();
        }
      },
      child: Scaffold(
        backgroundColor: OrangeColors.background,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTopBar(context, state, textScale, isShort),
              _buildExerciseChipsStrip(state),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(top: isShort ? 4 : 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const RestAlertHint(),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildExerciseHeader(
                              exercise,
                              currentSupersetLabel,
                              isShort,
                            ),
                            SizedBox(height: isShort ? 2 : 10),
                            _SetTable(
                              rows: rows,
                              compact: isShort,
                              editingDisabled:
                                  state.isLogging || state.isSavingSet,
                              onEditRow: (row) =>
                                  _openEditSetSheet(row, exercise.name),
                            ),
                            if (showVolume && volumeSummary != null) ...[
                              const SizedBox(height: 12),
                              _VolumeBlock(summary: volumeSummary),
                            ],
                          ],
                        ),
                      ),
                      if (moveSteppersIntoScroll) ...[
                        SizedBox(height: isShort ? 4 : 12),
                        Container(
                          padding: EdgeInsets.fromLTRB(
                            20,
                            isShort ? 0 : 4,
                            20,
                            0,
                          ),
                          decoration: const BoxDecoration(
                            color: OrangeColors.accent,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(24),
                            ),
                          ),
                          child: Column(
                            children: [
                              weightStepper,
                              const Divider(
                                color: OrangeColors.dividerOnAccent,
                                thickness: 1,
                                height: 1,
                              ),
                              repsStepper,
                            ],
                          ),
                        ),
                      ] else
                        const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
              _buildOrangePanel(
                state: state,
                isShort: isShort,
                includeSteppers: !moveSteppersIntoScroll,
                weightStepper: weightStepper,
                repsStepper: repsStepper,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    ActiveWorkoutState state,
    double textScale,
    bool isShort,
  ) {
    final elapsedWidget = Text(
      _formatElapsed(_elapsed),
      style: GoogleFonts.bricolageGrotesque(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: OrangeColors.text,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      maxLines: 1,
    );

    final finishButton = OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: OrangeColors.text,
        side: const BorderSide(color: OrangeColors.outline, width: 1),
        shape: const StadiumBorder(),
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: () => _showConfirmation(context, state),
      child: Text(
        'Finish',
        style: GoogleFonts.inter(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: OrangeColors.text,
        ),
      ),
    );

    if (textScale >= 1.5) {
      return Padding(
        padding: EdgeInsets.fromLTRB(20, isShort ? 2 : 8, 20, isShort ? 2 : 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: elapsedWidget),
            const SizedBox(width: 12),
            finishButton,
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(20, isShort ? 2 : 8, 20, isShort ? 2 : 4),
      child: SizedBox(
        height: 48,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Center(child: elapsedWidget),
            Align(alignment: Alignment.centerRight, child: finishButton),
          ],
        ),
      ),
    );
  }

  Widget _buildExerciseChipsStrip(ActiveWorkoutState state) {
    final groups = normalizeSupersetGroups([
      for (final e in state.exercises) e.exercise.supersetGroup,
    ]);
    final labels = supersetLabels([
      for (final e in state.exercises) e.exercise.supersetGroup,
    ]);
    final hasSuperset = labels.any((l) => l != null);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return SizedBox(
      height: hasSuperset ? 56 : 50,
      child: ListView.builder(
        controller: _chipScrollController,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 1),
        itemCount: state.exercises.length + 1,
        itemBuilder: (context, index) {
          if (index == state.exercises.length) {
            return IconButton(
              icon: const Icon(
                Icons.format_list_bulleted,
                color: OrangeColors.textSecondary,
                size: 22,
              ),
              tooltip: 'Overview',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: () => _showOverview(state),
            );
          }

          final prog = state.exercises[index];
          final isCurrent = index == state.currentIndex;
          final setsDone = countMainSets(prog.logged);
          final setsTarget = prog.exercise.targetSets;
          final isDone = setsDone >= setsTarget;
          final label = labels[index];
          final group = groups[index];
          final isLinked = group != null;
          final isFirstInGroup =
              isLinked && (index == 0 || groups[index - 1] != group);
          final isLastInGroup =
              isLinked &&
              (index == state.exercises.length - 1 ||
                  groups[index + 1] != group);

          final semanticLabel = isLinked
              ? 'Exercise ${index + 1} of ${state.exercises.length}: '
                    '${prog.exercise.name}, superset $label, '
                    '$setsDone of $setsTarget sets done'
              : 'Exercise ${index + 1} of ${state.exercises.length}: '
                    '${prog.exercise.name}, $setsDone of $setsTarget sets done';

          final chipTextColor = isCurrent
              ? OrangeColors.onAccent
              : OrangeColors.textSecondary;

          Widget chipChild;
          if (isLinked) {
            if (isDone && !isCurrent) {
              chipChild = textScale >= 1.3
                  ? Icon(Icons.check, size: 20, color: chipTextColor)
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check, size: 12, color: chipTextColor),
                        Text(
                          label!,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            height: 1.0,
                            color: chipTextColor,
                          ),
                        ),
                      ],
                    );
            } else {
              chipChild = Text(
                label!,
                style: GoogleFonts.inter(
                  fontSize: textScale >= 1.5 || label.length > 2 ? 12 : 14,
                  fontWeight: FontWeight.w600,
                  color: chipTextColor,
                ),
              );
            }
          } else if (isDone && !isCurrent) {
            chipChild = Icon(Icons.check, size: 20, color: chipTextColor);
          } else {
            chipChild = Text(
              '${index + 1}',
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: chipTextColor,
              ),
            );
          }

          final chipInner = Container(
            constraints: const BoxConstraints(
              minWidth: 44,
              minHeight: 44,
              maxHeight: 44,
            ),
            padding: isLinked && textScale >= 1.5
                ? const EdgeInsets.symmetric(horizontal: 8)
                : EdgeInsets.zero,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              color: isCurrent
                  ? OrangeColors.text
                  : isDone
                  ? OrangeColors.raised
                  : Colors.transparent,
              border: isCurrent || isDone
                  ? null
                  : Border.all(color: OrangeColors.outline, width: 1),
            ),
            child: Center(
              widthFactor: 1.0,
              heightFactor: 1.0,
              child: chipChild,
            ),
          );

          final chipButton = Semantics(
            button: true,
            selected: isCurrent,
            label: semanticLabel,
            onTap: () {
              ref.read(activeWorkoutControllerProvider.notifier).jumpTo(index);
              _scrollToCurrentChip(index);
            },
            excludeSemantics: true,
            child: InkWell(
              key: Key('exercise-chip-${index + 1}'),
              borderRadius: BorderRadius.circular(24),
              onTap: () {
                ref
                    .read(activeWorkoutControllerProvider.notifier)
                    .jumpTo(index);
                _scrollToCurrentChip(index);
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Center(child: chipInner),
                ),
              ),
            ),
          );

          if (!hasSuperset) {
            return Padding(
              padding: const EdgeInsets.only(right: 2),
              child: SizedBox(width: 48, height: 48, child: chipButton),
            );
          }

          return ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 50),
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.topCenter,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Align(alignment: Alignment.center, child: chipButton),
                ),
                if (isLinked)
                  Positioned(
                    left: isFirstInGroup ? 3 : 0,
                    right: isLastInGroup ? 3 : -1,
                    bottom: 1,
                    child: Container(
                      key: Key('superset-chip-bar-$index'),
                      height: 3,
                      decoration: BoxDecoration(
                        color: OrangeColors.accent,
                        borderRadius: BorderRadius.horizontal(
                          left: isFirstInGroup
                              ? const Radius.circular(1.5)
                              : Radius.zero,
                          right: isLastInGroup
                              ? const Radius.circular(1.5)
                              : Radius.zero,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildExerciseHeader(
    RoutineExercise exercise,
    String? supersetLabel,
    bool isShort,
  ) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final eyebrow = supersetLabel != null
        ? Semantics(
            label: 'Superset $supersetLabel, ${exercise.muscleGroup.label}',
            excludeSemantics: true,
            child: Text(
              '$supersetLabel superset · ${exercise.muscleGroup.label}',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w400,
                color: OrangeColors.textSecondary,
              ),
            ),
          )
        : Text(
            exercise.muscleGroup.label,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: OrangeColors.textSecondary,
            ),
          );

    final rawTitleColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        eyebrow,
        const SizedBox(height: 1),
        Text(
          exercise.name,
          style: GoogleFonts.bricolageGrotesque(
            fontSize: isShort ? 22 : 26,
            fontWeight: FontWeight.w700,
            height: 1.1,
            color: OrangeColors.text,
          ),
        ),
      ],
    );

    final titleColumn = supersetLabel != null
        ? IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  key: const Key('superset-header-bar'),
                  width: 4,
                  decoration: BoxDecoration(
                    color: OrangeColors.accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: rawTitleColumn),
              ],
            ),
          )
        : rawTitleColumn;

    final graphsButton = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: OrangeColors.text,
        side: const BorderSide(color: OrangeColors.outline, width: 1),
        shape: const StadiumBorder(),
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: () => _openGraphs(exercise.exerciseId, exercise.name),
      icon: const Icon(
        Icons.query_stats,
        size: 20,
        color: OrangeColors.textSecondary,
      ),
      label: Text(
        'Graphs',
        style: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: OrangeColors.text,
        ),
      ),
    );

    if (textScale >= 1.6) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          titleColumn,
          SizedBox(height: isShort ? 2 : 8),
          graphsButton,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: titleColumn),
        const SizedBox(width: 12),
        graphsButton,
      ],
    );
  }

  /// The row at the top of the panel: "+ Drop" for the last main set, or what
  /// is being set up with a Cancel button. Null when there is neither.
  Widget? _buildDropRow(ActiveWorkoutState state) {
    final draft = state.dropDraft;
    final offer = draft == null ? state.dropOffer : null;
    if (draft == null && offer == null) return null;

    final controller = ref.read(activeWorkoutControllerProvider.notifier);
    final exercise =
        state.exercises[offer?.exerciseIndex ?? state.currentIndex].exercise;
    final target =
        '${exercise.name}, set ${draft?.setNumber ?? offer!.main.setNumber}';
    final busy = state.isLogging || state.isSavingSet;

    final label = Text(
      draft == null ? target : 'Drop ${draft.dropIndex} for $target',
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: OrangeColors.onAccent,
      ),
    );

    final onPressed = draft != null
        ? controller.cancelDrop
        : (busy ? null : controller.startDrop);
    Widget button = OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: OrangeColors.onAccent,
        disabledForegroundColor: OrangeColors.onAccent.withValues(alpha: 0.5),
        side: BorderSide(
          color: OrangeColors.onAccent.withValues(
            alpha: onPressed == null ? 0.5 : 1,
          ),
          width: 1.5,
        ),
        shape: const StadiumBorder(),
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      onPressed: onPressed,
      child: Text(draft == null ? '+ Drop' : 'Cancel'),
    );
    if (draft == null) {
      button = Semantics(
        button: true,
        enabled: onPressed != null,
        label: 'Add a drop to $target',
        excludeSemantics: true,
        onTap: onPressed,
        child: button,
      );
    }

    return ConstrainedBox(
      key: const Key('drop-offer-row'),
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: draft == null
                ? label
                : Semantics(liveRegion: true, child: label),
          ),
          const SizedBox(width: 12),
          button,
        ],
      ),
    );
  }

  Widget _buildOrangePanel({
    required ActiveWorkoutState state,
    required bool isShort,
    required bool includeSteppers,
    required Widget weightStepper,
    required Widget repsStepper,
  }) {
    final rest = state.rest;
    final buttonHeight = isShort ? 56.0 : 60.0;
    final dropRow = _buildDropRow(state);

    return Container(
      padding: EdgeInsets.fromLTRB(20, isShort ? 4 : 8, 20, 0),
      decoration: BoxDecoration(
        color: OrangeColors.accent,
        borderRadius: includeSteppers
            ? const BorderRadius.vertical(top: Radius.circular(24))
            : BorderRadius.zero,
      ),
      child: SafeArea(
        top: false,
        minimum: EdgeInsets.only(bottom: isShort ? 6 : 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (dropRow != null) ...[
              dropRow,
              // Keeps the pill's outline clear of what is under it.
              const SizedBox(height: 4),
              if (rest.isActive || includeSteppers)
                const Divider(
                  color: OrangeColors.dividerOnAccent,
                  thickness: 1,
                  height: 1,
                ),
            ],
            if (rest.isActive) ...[
              _RestRow(
                remainingSeconds: rest.remainingSeconds,
                onMinus15: () => ref
                    .read(activeWorkoutControllerProvider.notifier)
                    .adjustRestTime(-15),
                onPlus15: () => ref
                    .read(activeWorkoutControllerProvider.notifier)
                    .adjustRestTime(15),
                onSkip: () => ref
                    .read(activeWorkoutControllerProvider.notifier)
                    .skipRest(),
              ),
              if (includeSteppers)
                const Divider(
                  color: OrangeColors.dividerOnAccent,
                  thickness: 1,
                  height: 1,
                ),
            ],
            if (includeSteppers) ...[
              weightStepper,
              const Divider(
                color: OrangeColors.dividerOnAccent,
                thickness: 1,
                height: 1,
              ),
              repsStepper,
            ],
            if (state.error != null) ...[
              const SizedBox(height: 6),
              ErrorBanner(
                userMessageFor(state.error!),
                onRetry: state.isLogging
                    ? null
                    : () => ref
                          .read(activeWorkoutControllerProvider.notifier)
                          .logSet(),
              ),
              const SizedBox(height: 8),
            ] else
              SizedBox(height: isShort ? 2 : 4),
            SizedBox(
              height: buttonHeight,
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: OrangeColors.onAccent,
                  foregroundColor: OrangeColors.text,
                  disabledBackgroundColor: OrangeColors.onAccent,
                  disabledForegroundColor: OrangeColors.text,
                  elevation: 0,
                  shape: const StadiumBorder(),
                ),
                onPressed: state.isLogging || state.isSavingSet
                    ? null
                    : () async {
                        await ref
                            .read(activeWorkoutControllerProvider.notifier)
                            .logSet();
                      },
                child: state.isLogging
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: OrangeColors.text,
                        ),
                      )
                    : Text(
                        state.dropDraft != null
                            ? 'Log drop'
                            : 'Log set ${state.currentSet}',
                        style: GoogleFonts.inter(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: OrangeColors.text,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SetTable extends StatelessWidget {
  final List<SetTableRowData> rows;
  final bool compact;
  final bool editingDisabled;
  final ValueChanged<SetTableRowData> onEditRow;

  const _SetTable({
    required this.rows,
    required this.compact,
    required this.editingDisabled,
    required this.onEditRow,
  });

  double _measureTextWidth(
    String text,
    TextStyle style,
    TextScaler textScaler,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final textScale = textScaler.scale(1.0);
    final rowMinHeight = compact ? 30.0 : 40.0;
    final defaultStyle = DefaultTextStyle.of(context).style;
    final headerStyle = GoogleFonts.inter(
      fontSize: 13,
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
      color: OrangeColors.textSecondary,
    );
    final numStyle = GoogleFonts.inter(
      fontSize: 15,
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
      color: OrangeColors.textSecondary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final effectiveHeaderStyle = defaultStyle.merge(headerStyle);
    final effectiveNumStyle = defaultStyle.merge(numStyle);

    const horizontalPad = 10.0;
    const colGap = 8.0;
    const iconsColWidth = 44.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final innerWidth = (constraints.maxWidth - horizontalPad * 2).clamp(
          0.0,
          2000.0,
        );

        final setHeadingWidth = _measureTextWidth(
          'Set',
          effectiveHeaderStyle,
          textScaler,
        );
        final lastHeadingWidth = _measureTextWidth(
          'Last time',
          effectiveHeaderStyle,
          textScaler,
        );
        final todayHeadingWidth = _measureTextWidth(
          'Today',
          effectiveHeaderStyle,
          textScaler,
        );
        final minHeadingRowWidth =
            setHeadingWidth +
            lastHeadingWidth +
            todayHeadingWidth +
            iconsColWidth +
            colGap * 3 +
            12.0;
        final stacked = textScale >= 1.6 || minHeadingRowWidth > innerWidth;

        var setColWidth = stacked ? 14.0 : setHeadingWidth;
        for (final row in rows) {
          final w = _measureTextWidth(
            '${row.setNumber}',
            effectiveNumStyle,
            textScaler,
          );
          if (w > setColWidth) setColWidth = w;
        }
        setColWidth = (setColWidth + 4.0).ceilToDouble();

        Widget stackedTable(double setColWidth) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final row in rows)
              _SetTableRow(
                row: row,
                minHeight: row.isDone ? 48.0 : rowMinHeight,
                compact: compact,
                stacked: true,
                setColWidth: setColWidth,
                lastColWidth: 0,
                colGap: colGap,
                iconsColWidth: iconsColWidth,
                horizontalPad: horizontalPad,
                editingDisabled: editingDisabled,
                onEdit: () => onEditRow(row),
              ),
          ],
        );
        if (stacked) return stackedTable(setColWidth);

        var lastColWidth = lastHeadingWidth;
        for (final row in rows) {
          for (final part in _shownParts(row.lastTimeParts, ifNone: 'None')) {
            final w = _measureTextWidth(part, effectiveNumStyle, textScaler);
            if (w > lastColWidth) lastColWidth = w;
          }
        }
        // Keep room for Today and the status icons, while never squeezing the
        // "Last time" heading onto two lines.
        final availableForLast =
            (innerWidth -
                    setColWidth -
                    todayHeadingWidth -
                    iconsColWidth -
                    colGap * 3 -
                    4.0)
                .clamp(0.0, innerWidth);
        final minLastCol = (lastHeadingWidth + 4.0).ceilToDouble();
        final preferredMaxLast = (innerWidth * 0.44).clamp(
          minLastCol,
          availableForLast > minLastCol ? availableForLast : minLastCol,
        );
        lastColWidth = (lastColWidth + 4.0).ceilToDouble();
        if (lastColWidth > preferredMaxLast) {
          lastColWidth = preferredMaxLast;
        }
        if (lastColWidth < minLastCol) {
          lastColWidth = minLastCol;
        }

        // A dropset wraps at its arrows only, so when one part is wider than
        // the Today column the rows stack instead.
        final todayColWidth =
            innerWidth -
            setColWidth -
            lastColWidth -
            iconsColWidth -
            colGap * 3;
        final todayStyle = effectiveNumStyle.copyWith(
          fontWeight: FontWeight.w600,
        );
        final partTooWide = rows.any(
          (row) =>
              row.todayParts.length > 1 &&
              _shownParts(row.todayParts).any(
                (part) =>
                    _measureTextWidth(part, todayStyle, textScaler) >
                    todayColWidth,
              ),
        );
        if (partTooWide) return stackedTable(setColWidth);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: horizontalPad,
                vertical: 3,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SizedBox(
                    width: setColWidth,
                    child: Text('Set', style: headerStyle),
                  ),
                  const SizedBox(width: colGap),
                  SizedBox(
                    width: lastColWidth,
                    child: Text('Last time', style: headerStyle),
                  ),
                  const SizedBox(width: colGap),
                  Expanded(child: Text('Today', style: headerStyle)),
                  const SizedBox(width: colGap),
                  const SizedBox(width: iconsColWidth),
                ],
              ),
            ),
            for (final row in rows)
              _SetTableRow(
                row: row,
                minHeight: row.isDone ? 48.0 : rowMinHeight,
                compact: compact,
                stacked: false,
                setColWidth: setColWidth,
                lastColWidth: lastColWidth,
                colGap: colGap,
                iconsColWidth: iconsColWidth,
                horizontalPad: horizontalPad,
                editingDisabled: editingDisabled,
                onEdit: () => onEditRow(row),
              ),
          ],
        );
      },
    );
  }
}

/// The texts of one cell: the first part, then each drop with its arrow.
/// [prefix] goes before the first part; [ifNone] is used when there are none.
List<String> _shownParts(
  List<String> parts, {
  String prefix = '',
  String? ifNone,
}) => parts.isEmpty
    ? [if (ifNone != null) '$prefix$ifNone']
    : ['$prefix${parts.first}', for (final p in parts.skip(1)) '→ $p'];

class _SetTableRow extends StatelessWidget {
  final SetTableRowData row;
  final double minHeight;
  final bool compact;
  final bool stacked;
  final double setColWidth;
  final double lastColWidth;
  final double colGap;
  final double iconsColWidth;
  final double horizontalPad;
  final bool editingDisabled;
  final VoidCallback onEdit;

  const _SetTableRow({
    required this.row,
    required this.minHeight,
    required this.compact,
    required this.stacked,
    required this.setColWidth,
    required this.lastColWidth,
    required this.colGap,
    required this.iconsColWidth,
    required this.horizontalPad,
    required this.editingDisabled,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final canEdit = row.isDone && !editingDisabled && row.loggedSet?.id != null;
    final numStyle = GoogleFonts.inter(
      fontSize: 15,
      fontWeight: FontWeight.w400,
      color: row.isCurrent ? OrangeColors.text : OrangeColors.textSecondary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final todayStyle = GoogleFonts.inter(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      color: OrangeColors.text,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final bestBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: OrangeColors.accent, width: 1.5),
      ),
      child: Text(
        'Best',
        style: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: OrangeColors.text,
          height: 1.1,
        ),
      ),
    );

    final doneIcons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.check_circle_outline,
          size: 20,
          color: OrangeColors.accent,
        ),
        const SizedBox(width: 4),
        const Icon(
          Icons.edit_outlined,
          size: 18,
          color: OrangeColors.textSecondary,
        ),
      ],
    );

    // The Best mark sits with the main set, before any drops.
    Widget todayCell({String prefix = ''}) {
      final parts = _shownParts(row.todayParts, prefix: prefix);
      return Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(parts.first, style: todayStyle),
          if (row.isBest) bestBadge,
          for (final part in parts.skip(1)) Text(part, style: todayStyle),
        ],
      );
    }

    final rowContent = Container(
      constraints: BoxConstraints(minHeight: minHeight),
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPad,
        vertical: compact ? 3 : 5,
      ),
      decoration: row.isCurrent
          ? BoxDecoration(
              color: OrangeColors.card,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: OrangeColors.accent, width: 1.5),
            )
          : null,
      child: stacked
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: setColWidth,
                  child: Text('${row.setNumber}', style: numStyle),
                ),
                SizedBox(width: colGap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final part in _shownParts(
                            row.lastTimeParts,
                            prefix: 'Last ',
                            ifNone: 'None',
                          ))
                            Text(part, style: numStyle),
                        ],
                      ),
                      if (row.todayParts.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        todayCell(prefix: 'Today '),
                      ],
                    ],
                  ),
                ),
                if (row.isDone) ...[
                  SizedBox(width: colGap),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: doneIcons,
                  ),
                ],
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: setColWidth,
                  child: Text('${row.setNumber}', style: numStyle),
                ),
                SizedBox(width: colGap),
                SizedBox(
                  width: lastColWidth,
                  child: Wrap(
                    spacing: 6,
                    children: [
                      for (final part in _shownParts(
                        row.lastTimeParts,
                        ifNone: 'None',
                      ))
                        Text(part, style: numStyle),
                    ],
                  ),
                ),
                SizedBox(width: colGap),
                Expanded(
                  child: row.todayParts.isEmpty
                      ? const SizedBox.shrink()
                      : todayCell(),
                ),
                SizedBox(width: colGap),
                SizedBox(
                  width: iconsColWidth,
                  child: row.isDone ? doneIcons : const SizedBox.shrink(),
                ),
              ],
            ),
    );

    if (!row.isDone) {
      return Semantics(
        key: Key('set-row-${row.setNumber}'),
        container: true,
        excludeSemantics: true,
        label: row.semanticLabel,
        child: rowContent,
      );
    }

    return Semantics(
      key: Key('set-row-${row.setNumber}'),
      container: true,
      button: true,
      enabled: canEdit,
      excludeSemantics: true,
      label: row.semanticLabel,
      onTapHint: 'edit this set',
      onTap: canEdit ? onEdit : null,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: canEdit ? onEdit : null,
          child: rowContent,
        ),
      ),
    );
  }
}

class _VolumeBlock extends StatelessWidget {
  final ExerciseVolumeSummary summary;

  const _VolumeBlock({required this.summary});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: summary.semanticLabel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: summary.todayNumberText,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: OrangeColors.text,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      TextSpan(
                        text: ' so far today',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          color: OrangeColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                summary.lastTimeText,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: OrangeColors.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          MetricBarChart(
            points: summary.bars,
            formatAxisValue: (_) => '',
            formatLatestLabel: (_) => '',
            semanticLabel: summary.semanticLabel,
            showAxes: false,
            height: 68,
          ),
          Container(height: 1, color: OrangeColors.divider),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(summary.firstDateLabel, style: OrangeTypography.chartAxis),
              Text('Today', style: OrangeTypography.chartAxis),
            ],
          ),
        ],
      ),
    );
  }
}

class _RestRow extends StatelessWidget {
  final int remainingSeconds;
  final VoidCallback onMinus15;
  final VoidCallback onPlus15;
  final VoidCallback onSkip;

  const _RestRow({
    required this.remainingSeconds,
    required this.onMinus15,
    required this.onPlus15,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    final btnStyle = TextButton.styleFrom(
      foregroundColor: OrangeColors.onAccent,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
    );

    return SizedBox(
      key: const Key('rest-bar'),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 2,
        runSpacing: 0,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.timer_outlined,
                size: 20,
                color: OrangeColors.onAccent,
              ),
              const SizedBox(width: 6),
              Text(
                formatRestTime(remainingSeconds),
                style: GoogleFonts.inter(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: OrangeColors.onAccent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'rest',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  color: OrangeColors.onAccent,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 0,
            runSpacing: 0,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                style: btnStyle,
                onPressed: onMinus15,
                child: const Text('-15 s'),
              ),
              TextButton(
                style: btnStyle,
                onPressed: onPlus15,
                child: const Text('+15 s'),
              ),
              TextButton(
                style: btnStyle,
                onPressed: onSkip,
                child: const Tooltip(message: 'Skip rest', child: Text('Skip')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The "End Workout?" sheet. It stays open while a request runs (spinner on
/// the button, nothing else tappable), shows a plain message with Try again if
/// the request fails, and only closes once the server has said yes.
class _EndWorkoutSheet extends ConsumerStatefulWidget {
  final int totalLogged;
  final void Function(FinishResult result) onFinished;
  final VoidCallback onDiscarded;

  const _EndWorkoutSheet({
    required this.totalLogged,
    required this.onFinished,
    required this.onDiscarded,
  });

  @override
  ConsumerState<_EndWorkoutSheet> createState() => _EndWorkoutSheetState();
}

enum _SheetAction { finish, discard }

class _EndWorkoutSheetState extends ConsumerState<_EndWorkoutSheet> {
  _SheetAction? _running;
  _SheetAction? _failed;
  String? _errorMessage;

  Future<void> _finish() async {
    if (_running != null) return;
    setState(() {
      _running = _SheetAction.finish;
      _errorMessage = null;
    });
    try {
      final result = await ref
          .read(activeWorkoutControllerProvider.notifier)
          .finish();
      // The sheet is about to close; no need to reset the spinner.
      widget.onFinished(result);
    } catch (e) {
      debugPrint('Finish workout failed: $e');
      if (mounted) {
        setState(() {
          _running = null;
          _failed = _SheetAction.finish;
          _errorMessage = userMessageFor(e);
        });
      }
    }
  }

  Future<void> _confirmAndDiscard() async {
    if (_running != null) return;
    final confirmed = await confirmDestructive(
      context,
      title: 'Discard this workout?',
      message: widget.totalLogged == 0
          ? "You haven't logged any sets. This can't be undone."
          : "You have logged ${pluralize(widget.totalLogged, 'set')}. "
                "This can't be undone.",
      confirmLabel: 'Discard workout',
    );
    if (!confirmed || !mounted) return;
    await _discard();
  }

  Future<void> _discard() async {
    if (_running != null) return;
    setState(() {
      _running = _SheetAction.discard;
      _errorMessage = null;
    });
    try {
      await ref.read(activeWorkoutControllerProvider.notifier).discard();
      widget.onDiscarded();
    } catch (e) {
      debugPrint('Discard workout failed: $e');
      if (mounted) {
        setState(() {
          _running = null;
          _failed = _SheetAction.discard;
          _errorMessage = userMessageFor(e);
        });
      }
    }
  }

  void _retry() {
    if (_failed == _SheetAction.discard) {
      _discard();
    } else {
      _finish();
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;
    final busy = _running != null;
    final loggedLabel =
        'You currently have ${pluralize(widget.totalLogged, 'set')} logged.';
    return PopScope(
      canPop: !busy,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 20),
                    decoration: BoxDecoration(
                      color: OrangeColors.outline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Semantics(
                  header: true,
                  child: Text(
                    'End Workout?',
                    style: OrangeTypography.screenTitle,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  loggedLabel,
                  style: OrangeTypography.bodyMuted,
                  textAlign: TextAlign.center,
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 16),
                  ErrorBanner(_errorMessage!, onRetry: _retry),
                ],
                const SizedBox(height: 24),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: OrangeColors.accent,
                    foregroundColor: OrangeColors.onAccent,
                    minimumSize: const Size.fromHeight(48),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: busy ? null : _finish,
                  child: _running == _SheetAction.finish
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: OrangeColors.onAccent,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Flexible(
                              child: Text(
                                'Finishing...',
                                style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        )
                      : Text(
                          'Finish workout',
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            color: OrangeColors.onAccent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    side: const BorderSide(color: OrangeColors.outline),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: busy ? null : () => Navigator.of(context).pop(),
                  child: Text(
                    'Keep going',
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: OrangeColors.text,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: OrangeColors.error,
                  ),
                  onPressed: busy ? null : _confirmAndDiscard,
                  child: _running == _SheetAction.discard
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: OrangeColors.error,
                          ),
                        )
                      : const Text('Discard workout'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
