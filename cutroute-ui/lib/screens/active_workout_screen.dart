import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/utils/pluralize.dart';
import '../core/widgets/confirm_destructive.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/number_stepper.dart';
import '../features/workouts/active_workout_controller.dart';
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
      final state = ref.read(activeWorkoutControllerProvider).value;
      if (state != null) {
        setState(() {
          _elapsed = DateTime.now().difference(state.session.startTime);
        });
      }
    });
  }

  String _formatElapsed(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60);
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  void _scrollToCurrentChip(int index) {
    if (!_chipScrollController.hasClients) return;
    const chipWidth = 52.0;
    final targetOffset = (index * chipWidth) - 100.0;
    _chipScrollController.animateTo(
      targetOffset.clamp(0.0, _chipScrollController.position.maxScrollExtent),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  void _showOverview(ActiveWorkoutState state) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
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

  void _showConfirmation(BuildContext context, ActiveWorkoutState state) {
    final totalLogged = state.exercises.fold<int>(
      0,
      (sum, e) => sum + e.logged.length,
    );

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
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
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surfaceContainer,
        title: Text('Leave this workout?', style: AppTypography.titleLarge),
        content: Text(
          'It stays open and you can resume it from Workouts.',
          style: AppTypography.bodyMedium.copyWith(color: AppColors.onSurface),
        ),
        actionsOverflowDirection: VerticalDirection.down,
        actionsOverflowButtonSpacing: 8,
        actions: [
          TextButton(
            autofocus: true,
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: AppColors.primary,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Stay'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(48, 48),
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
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

  String _formatWeight(double kg) =>
      kg == kg.roundToDouble() ? kg.toInt().toString() : kg.toString();

  String _formatPrevious(PreviousSets? prev) {
    if (prev == null || prev.sets.isEmpty) return 'No previous logs';
    final sets = prev.sets;
    final first = sets.first;
    final sameWeight = sets.every((s) => s.weightKg == first.weightKg);
    final sameReps = sets.every((s) => s.reps == first.reps);
    if (sameWeight && sameReps) {
      return 'Last time: ${sets.length} x ${first.reps} at ${_formatWeight(first.weightKg)} kg';
    }
    final maxWeight = sets
        .map((s) => s.weightKg)
        .reduce((a, b) => a > b ? a : b);
    return 'Last time: ${pluralize(sets.length, 'set')} up to ${_formatWeight(maxWeight)} kg';
  }

  @override
  Widget build(BuildContext context) {
    final asyncState = ref.watch(activeWorkoutControllerProvider);

    return asyncState.when(
      loading: () => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          automaticallyImplyLeading: false,
          leading: IconButton(
            icon: const Icon(Icons.close, color: AppColors.onSurface),
            tooltip: 'Close',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: () => _leaveScreen(context),
          ),
        ),
        body: const Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      ),
      error: (err, _) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          automaticallyImplyLeading: false,
          leading: IconButton(
            icon: const Icon(Icons.close, color: AppColors.onSurface),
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
                  color: AppColors.error,
                ),
                const SizedBox(height: 16),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _startErrorMessage(err),
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.error,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.onPrimary,
                    minimumSize: const Size.fromHeight(48),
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
                    foregroundColor: AppColors.onSurface,
                    minimumSize: const Size.fromHeight(48),
                    side: const BorderSide(color: AppColors.outlineVariant),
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
          return const Scaffold(backgroundColor: AppColors.background);
        }
        _redirectScheduled = false;

        final currentProg = state.exercises[state.currentIndex];
        final exercise = currentProg.exercise;
        final nextEx = state.currentIndex < state.exercises.length - 1
            ? state.exercises[state.currentIndex + 1].exercise
            : null;

        return PopScope<Object?>(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _confirmLeave();
          },
          child: Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppBar(
              backgroundColor: AppColors.background,
              elevation: 0,
              // FINISH is the one way out; its sheet offers Keep going and Discard too.
              automaticallyImplyLeading: false,
              title: Text(
                _formatElapsed(_elapsed),
                style: AppTypography.metricSmall.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              centerTitle: true,
              actions: [
                TextButton(
                  onPressed: () => _showConfirmation(context, state),
                  child: Text(
                    'FINISH',
                    style: AppTypography.labelLarge.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
            body: Column(
              children: [
                // Exercise Numbered Chips Strip
                _buildExerciseChipsStrip(state),
                const Divider(color: AppColors.outlineVariant, height: 1),

                // Main Exercise Logging Area
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Muscle Group & Exercise Name
                        Text(
                          exercise.muscleGroup.label.toUpperCase(),
                          style: AppTypography.overline.copyWith(
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          exercise.name,
                          textAlign: TextAlign.center,
                          style: AppTypography.titleLarge.copyWith(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),

                        // Next Exercise Hint
                        if (nextEx != null)
                          Text(
                            'Next: ${nextEx.name}',
                            style: AppTypography.bodySmall.copyWith(
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                        const SizedBox(height: 4),

                        // Last time performance
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _formatPrevious(currentProg.previous),
                            style: AppTypography.labelSmall.copyWith(
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Set Dots
                        _buildSetDots(currentProg, state.currentSet),
                        const SizedBox(height: 10),

                        // Steppers for Weight and Reps (stacked for comfortable one-hand reach & responsive text scaling)
                        NumberStepper(
                          label: 'Weight',
                          value: state.weightKg,
                          unit: 'kg',
                          step: 2.5,
                          min: 0,
                          max: 1000,
                          minusKey: const Key('stepper-weight-minus'),
                          plusKey: const Key('stepper-weight-plus'),
                          spokenUnit: 'kilograms',
                          onChanged: (val) {
                            ref
                                .read(activeWorkoutControllerProvider.notifier)
                                .setWeight(val.toDouble());
                          },
                        ),
                        const SizedBox(height: 8),
                        NumberStepper(
                          label: 'Reps',
                          value: state.reps,
                          unit: 'reps',
                          step: 1,
                          min: 0,
                          max: 100,
                          minusKey: const Key('stepper-reps-minus'),
                          plusKey: const Key('stepper-reps-plus'),
                          onChanged: (val) {
                            ref
                                .read(activeWorkoutControllerProvider.notifier)
                                .setReps(val.toInt());
                          },
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),

                // Rest Bar & Log Set Bottom Section
                _buildBottomActions(state),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildExerciseChipsStrip(ActiveWorkoutState state) {
    return Container(
      height: 56,
      color: AppColors.surfaceContainerLowest,
      child: ListView.builder(
        controller: _chipScrollController,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        itemCount: state.exercises.length + 1,
        itemBuilder: (context, index) {
          if (index == state.exercises.length) {
            // Overview list icon button
            return IconButton(
              icon: const Icon(
                Icons.format_list_bulleted,
                color: AppColors.onSurfaceVariant,
              ),
              tooltip: 'Overview',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: () => _showOverview(state),
            );
          }

          final prog = state.exercises[index];
          final isCurrent = index == state.currentIndex;
          final isDone = prog.logged.length >= prog.exercise.targetSets;

          final setsDone = prog.logged.length;
          final setsTarget = prog.exercise.targetSets;
          return Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Semantics(
              button: true,
              selected: isCurrent,
              label:
                  'Exercise ${index + 1} of ${state.exercises.length}: '
                  '${prog.exercise.name}, $setsDone of $setsTarget sets done',
              onTap: () {
                ref
                    .read(activeWorkoutControllerProvider.notifier)
                    .jumpTo(index);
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
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isCurrent
                            ? AppColors.primary
                            : isDone
                            ? AppColors.surfaceContainerHighest
                            : AppColors.surfaceContainerLow,
                        border: isCurrent
                            ? null
                            : Border.all(
                                color: isDone
                                    ? AppColors.primary.withValues(alpha: 0.5)
                                    : AppColors.outlineVariant.withValues(
                                        alpha: 0.3,
                                      ),
                              ),
                      ),
                      child: Center(
                        child: isDone && !isCurrent
                            ? const Icon(
                                Icons.check,
                                size: 18,
                                color: AppColors.primary,
                              )
                            : Text(
                                '${index + 1}',
                                style: AppTypography.labelLarge.copyWith(
                                  color: isCurrent
                                      ? AppColors.onPrimary
                                      : AppColors.onSurface,
                                  fontWeight: isCurrent
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSetDots(ExerciseProgress prog, int currentSet) {
    final target = prog.exercise.targetSets;
    final shownSet = currentSet.clamp(1, target < 1 ? 1 : target);
    return Semantics(
      container: true,
      label: 'Set $shownSet of $target',
      excludeSemantics: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(target, (idx) {
          final setNum = idx + 1;
          final isCompleted = prog.logged.length >= setNum;
          final isCurrent = setNum == currentSet && !isCompleted;

          return Container(
            width: 14,
            height: 14,
            margin: const EdgeInsets.symmetric(horizontal: 5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isCompleted
                  ? AppColors.primary
                  : isCurrent
                  ? AppColors.primaryContainer.withValues(alpha: 0.3)
                  : AppColors.surfaceContainerHighest,
              border: isCurrent
                  ? Border.all(color: AppColors.primary, width: 2)
                  : null,
            ),
          );
        }),
      ),
    );
  }

  Widget _buildBottomActions(ActiveWorkoutState state) {
    final rest = state.rest;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        border: const Border(
          top: BorderSide(color: AppColors.outlineVariant, width: 0.5),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Rest bar if timer is active
            if (rest.isActive) ...[
              Container(
                key: const Key('rest-bar'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.timer_outlined,
                            size: 20,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${rest.remainingSeconds}s',
                            style: AppTypography.metricSmall.copyWith(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          TextButton(
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => ref
                                .read(activeWorkoutControllerProvider.notifier)
                                .adjustRestTime(-15),
                            child: const Text('-15s'),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => ref
                                .read(activeWorkoutControllerProvider.notifier)
                                .adjustRestTime(15),
                            child: const Text('+15s'),
                          ),
                          IconButton(
                            icon: const Icon(Icons.skip_next, size: 20),
                            tooltip: 'Skip rest',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            style: IconButton.styleFrom(
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => ref
                                .read(activeWorkoutControllerProvider.notifier)
                                .skipRest(),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],

            if (state.error != null) ...[
              ErrorBanner(
                userMessageFor(state.error!),
                onRetry: state.isLogging
                    ? null
                    : () => ref
                          .read(activeWorkoutControllerProvider.notifier)
                          .logSet(),
              ),
              const SizedBox(height: 12),
            ],

            // 56 dp full-width "Log set N" button
            SizedBox(
              height: 56,
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: state.isLogging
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
                          strokeWidth: 2,
                          color: AppColors.onPrimary,
                        ),
                      )
                    : Text(
                        'Log set ${state.currentSet}',
                        style: AppTypography.titleMedium.copyWith(
                          color: AppColors.onPrimary,
                          fontWeight: FontWeight.bold,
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
                      color: AppColors.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  'End Workout?',
                  style: AppTypography.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  loggedLabel,
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 16),
                  ErrorBanner(_errorMessage!, onRetry: _retry),
                ],
                const SizedBox(height: 24),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.onPrimary,
                    minimumSize: const Size.fromHeight(48),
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
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 12),
                            Flexible(
                              child: Text(
                                'Finishing...',
                                style: AppTypography.labelLarge.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        )
                      : Text(
                          'Finish workout',
                          style: AppTypography.labelLarge.copyWith(
                            color: AppColors.onPrimary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    side: const BorderSide(color: AppColors.outlineVariant),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: busy ? null : () => Navigator.of(context).pop(),
                  child: Text(
                    'Keep going',
                    style: AppTypography.labelLarge.copyWith(
                      color: AppColors.onSurface,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: AppColors.error,
                  ),
                  onPressed: busy ? null : _confirmAndDiscard,
                  child: _running == _SheetAction.discard
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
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
