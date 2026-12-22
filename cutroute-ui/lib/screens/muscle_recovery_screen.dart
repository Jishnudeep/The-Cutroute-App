import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/api/api_exception.dart';
import '../core/models/muscle_group.dart';
import '../core/theme/orange_theme.dart';
import '../core/utils/pluralize.dart';
import '../core/widgets/error_banner.dart';
import '../features/recovery/recovery_body_map.dart';
import '../features/recovery/recovery_logic.dart';
import '../features/recovery/recovery_providers.dart';
import '../features/routines/routine_editor_controller.dart';
import '../features/routines/routine_list_controller.dart';
import '../features/routines/routine_models.dart';
import '../features/workouts/active_workout_controller.dart';
import '../features/workouts/workout_detail_providers.dart';
import '../features/workouts/workout_models.dart';
import '../features/workouts/workout_orange_widgets.dart';
import '../features/workouts/workout_start_flow.dart';
import 'workouts_routines_screen.dart'
    show activeWorkoutSessionProvider, workoutCalendarProvider;

export '../features/recovery/recovery_providers.dart'
    show muscleRecoveryProvider, recoveryHistoryProvider;

class MuscleRecoveryScreen extends ConsumerStatefulWidget {
  const MuscleRecoveryScreen({super.key});

  @override
  ConsumerState<MuscleRecoveryScreen> createState() =>
      _MuscleRecoveryScreenState();
}

class _MuscleRecoveryScreenState extends ConsumerState<MuscleRecoveryScreen> {
  MuscleGroup? _selectedMuscle;
  bool _userSelectedMuscle = false;
  bool _noEstimateExpanded = false;
  bool _isStarting = false;

  void _handleBack() {
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
    } else if (router != null) {
      router.go('/workouts');
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(muscleRecoveryProvider);
    ref.invalidate(routineListControllerProvider);
    ref.invalidate(activeWorkoutSessionProvider);
    ref.invalidate(recoveryHistoryProvider);
    try {
      await ref.read(muscleRecoveryProvider.future);
    } catch (_) {
      // Error state is rendered by the AsyncValue watcher.
    }
  }

  void _retryActionSources({
    required bool routinesFailed,
    required bool activeFailed,
    required bool historyFailed,
  }) {
    if (routinesFailed) {
      ref.read(routineListControllerProvider.notifier).refresh();
    }
    if (activeFailed) {
      ref.invalidate(activeWorkoutSessionProvider);
    }
    if (historyFailed) {
      ref.invalidate(recoveryHistoryProvider);
    }
  }

  void _pushActiveWorkout() {
    unawaited(
      pushActiveWorkoutRoute(
        context,
        onReturned: () {
          ref.invalidate(activeWorkoutSessionProvider);
          ref.invalidate(workoutCalendarProvider);
          ref.invalidate(recoveryHistoryProvider);
          ref.invalidate(muscleRecoveryProvider);
        },
      ),
    );
  }

  Future<void> _openBuildRoutine() async {
    if (_isStarting) return;
    ref.read(routineEditorControllerProvider.notifier).startNew();
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      await router.push('/routine/new');
    } else {
      await Navigator.of(context).pushNamed('/routine/new');
    }
    if (mounted) {
      ref.read(routineListControllerProvider.notifier).refresh();
    }
  }

  Future<void> _resumeActive(WorkoutSession session) async {
    if (_isStarting) return;
    final matching = findLoadedRoutineById(ref, session.routineId);
    if (matching == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "This workout's routine was deleted. You can discard it.",
          ),
        ),
      );
      return;
    }
    setState(() => _isStarting = true);
    unawaited(
      ref
          .read(activeWorkoutControllerProvider.notifier)
          .resume(matching, session),
    );
    _pushActiveWorkout();
    if (mounted) {
      setState(() => _isStarting = false);
    }
  }

  Future<void> _startNextRoutine(Routine routine) async {
    if (_isStarting) return;
    setState(() => _isStarting = true);
    await startRoutineWithConflictCheck(
      ref: ref,
      routine: routine,
      onReadyToNavigate: _pushActiveWorkout,
      onConflict: (existingSession) {
        if (!mounted) return;
        showUnfinishedWorkoutDialog(
          context,
          ref,
          routine,
          existingSession,
          orangeTheme: true,
          onPushActiveWorkout: _pushActiveWorkout,
          onDiscardedAndStarted: () {
            if (mounted) {
              ref.invalidate(activeWorkoutSessionProvider);
            }
          },
        );
      },
    );
    if (mounted) {
      setState(() => _isStarting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final recoveryAsync = ref.watch(muscleRecoveryProvider);

    return OrangeThemeScope(
      child: Scaffold(
        backgroundColor: OrangeColors.background,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OrangeScreenHeader(title: 'Recovery', onBack: _handleBack),
              Expanded(
                child: recoveryAsync.when(
                  loading: () => _buildLoading(),
                  error: (err, _) {
                    debugPrint('Failed to load recovery: $err');
                    return Padding(
                      padding: const EdgeInsets.all(20),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ErrorBanner(
                          userMessageFor(err),
                          onRetry: () => ref.invalidate(muscleRecoveryProvider),
                        ),
                      ),
                    );
                  },
                  data: (states) => _buildContent(states),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoading() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: const [
        OrangeSkeletonCard(height: 156),
        SizedBox(height: 12),
        OrangeSkeletonCard(height: 360),
        SizedBox(height: 12),
        OrangeSkeletonCard(height: 140),
      ],
    );
  }

  Widget _buildContent(List<MuscleRecovery> states) {
    final now = ref.watch(workoutsClockProvider)();
    final routinesAsync = ref.watch(routineListControllerProvider);
    final activeAsync = ref.watch(activeWorkoutSessionProvider);
    final historyAsync = ref.watch(recoveryHistoryProvider);

    final sections = buildRecoverySections(states, now);
    final effectiveSelection = _userSelectedMuscle
        ? _selectedMuscle
        : sections.initialSelection;

    final actionLoading =
        routinesAsync.isLoading ||
        activeAsync.isLoading ||
        historyAsync.isLoading;
    final routinesFailed = routinesAsync.hasError;
    final activeFailed = activeAsync.hasError;
    final historyFailed = historyAsync.hasError;
    final actionFailed = routinesFailed || activeFailed || historyFailed;

    final activeSession = (!activeFailed && activeAsync.hasValue)
        ? activeAsync.value
        : null;
    final routines = (!routinesFailed && routinesAsync.hasValue)
        ? routinesAsync.value
        : null;
    final history = (!historyFailed && historyAsync.hasValue)
        ? historyAsync.value
        : null;

    final nextRoutine = (!actionLoading && !actionFailed && routines != null)
        ? pickNextRoutine(routines, history ?? const [])
        : null;

    final advice = buildRecoveryLead(
      states: states,
      nextRoutine: actionLoading || actionFailed ? null : nextRoutine,
      hasActiveWorkout: activeSession != null,
    );

    final byGroup = {for (final s in states) s.muscleGroup: s};

    String buttonLabel;
    VoidCallback? buttonAction;
    if (actionFailed) {
      buttonLabel = 'Try again';
      buttonAction = () => _retryActionSources(
        routinesFailed: routinesFailed,
        activeFailed: activeFailed,
        historyFailed: historyFailed,
      );
    } else if (actionLoading) {
      buttonLabel = '';
      buttonAction = null;
    } else if (activeSession != null) {
      buttonLabel = 'Resume workout';
      buttonAction = _isStarting ? null : () => _resumeActive(activeSession);
    } else if (nextRoutine == null) {
      buttonLabel = 'Build a routine';
      buttonAction = _isStarting ? null : _openBuildRoutine;
    } else {
      buttonLabel = 'Start ${nextRoutine.name}';
      buttonAction = _isStarting ? null : () => _startNextRoutine(nextRoutine);
    }

    return RefreshIndicator(
      color: OrangeColors.accent,
      backgroundColor: OrangeColors.card,
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          _RecoveryLeadCard(
            advice: advice,
            buttonLabel: buttonLabel,
            isBusy: actionLoading || _isStarting,
            onPressed: buttonAction,
          ),
          const SizedBox(height: 12),
          OrangeCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _RecoveryLegend(),
                const SizedBox(height: 12),
                RecoveryBodyMap(
                  states: states,
                  selected: effectiveSelection,
                  onSelect: (muscle) {
                    setState(() {
                      _userSelectedMuscle = true;
                      _selectedMuscle = muscle;
                    });
                  },
                ),
                const SizedBox(height: 14),
                const Divider(
                  color: OrangeColors.divider,
                  thickness: 1,
                  height: 1,
                ),
                const SizedBox(height: 12),
                _SelectedMuscleSummary(
                  selected: effectiveSelection,
                  state: effectiveSelection == null
                      ? null
                      : byGroup[effectiveSelection],
                  now: now,
                ),
              ],
            ),
          ),
          if (sections.stillRecovering.isNotEmpty) ...[
            const SizedBox(height: 12),
            OrangeCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    container: true,
                    header: true,
                    child: Text(
                      'Still recovering',
                      style: OrangeTypography.cardTitle,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (var i = 0; i < sections.stillRecovering.length; i++) ...[
                    if (i > 0)
                      const Divider(
                        color: OrangeColors.divider,
                        thickness: 1,
                        height: 1,
                      ),
                    _StillRecoveringRow(
                      item: sections.stillRecovering[i],
                      now: now,
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (sections.readyGroups.isNotEmpty) ...[
            const SizedBox(height: 12),
            OrangeCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    container: true,
                    header: true,
                    child: Text('Ready', style: OrangeTypography.cardTitle),
                  ),
                  const SizedBox(height: 4),
                  for (var i = 0; i < sections.readyGroups.length; i++) ...[
                    if (i > 0)
                      const Divider(
                        color: OrangeColors.divider,
                        thickness: 1,
                        height: 1,
                      ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 60),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              sections.readyGroups[i].label,
                              style: OrangeTypography.rowTitle,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              sections.readyGroups[i].trainedLabel,
                              style: OrangeTypography.rowSubtitle,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (sections.noEstimate.isNotEmpty) ...[
            const SizedBox(height: 12),
            _NoEstimateCard(
              muscles: sections.noEstimate,
              expanded: _noEstimateExpanded,
              onToggle: () =>
                  setState(() => _noEstimateExpanded = !_noEstimateExpanded),
            ),
          ],
          const SizedBox(height: 12),
          OrangeCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  container: true,
                  header: true,
                  child: Text(
                    'How this is estimated',
                    style: OrangeTypography.cardTitle,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  "Each muscle has a set rest time of 1 to 3 days. Rating a "
                  "workout harder makes it longer. The number of sets isn't "
                  "counted, so treat this as a rough guide.",
                  style: OrangeTypography.bodyMuted.copyWith(height: 1.45),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RecoveryLeadCard extends StatelessWidget {
  final RecoveryLeadAdvice advice;
  final String buttonLabel;
  final bool isBusy;
  final VoidCallback? onPressed;

  const _RecoveryLeadCard({
    required this.advice,
    required this.buttonLabel,
    required this.isBusy,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: OrangeColors.accent,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: OrangeWordFitHeadline(
              text: advice.title,
              style: GoogleFonts.bricolageGrotesque(
                fontSize: 32,
                fontWeight: FontWeight.w800,
                height: 1.08,
                letterSpacing: 0,
                color: OrangeColors.onAccent,
              ),
            ),
          ),
          if (advice.restLine != null) ...[
            const SizedBox(height: 6),
            Text(advice.restLine!, style: OrangeTypography.heroBody),
          ],
          if (advice.conflictLine != null) ...[
            const SizedBox(height: 6),
            Text(advice.conflictLine!, style: OrangeTypography.heroBody),
          ],
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: OrangeColors.onAccent,
                foregroundColor: OrangeColors.text,
                disabledBackgroundColor: OrangeColors.onAccent,
                disabledForegroundColor: OrangeColors.text,
                minimumSize: const Size(48, 52),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                elevation: 0,
                shape: const StadiumBorder(),
              ),
              onPressed: onPressed,
              child: isBusy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: OrangeColors.text,
                      ),
                    )
                  : Text(
                      buttonLabel,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0,
                        color: OrangeColors.text,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecoveryLegend extends StatelessWidget {
  const _RecoveryLegend();

  @override
  Widget build(BuildContext context) {
    Widget item(Color color, String label) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(child: Text(label, style: OrangeTypography.cardSubtitle)),
        ],
      );
    }

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 12,
      runSpacing: 8,
      children: [
        item(OrangeColors.recoveryReady, 'Ready'),
        item(OrangeColors.recoveryAlmost, 'Almost'),
        item(OrangeColors.recoveryResting, 'Resting'),
        item(OrangeColors.recoveryNone, 'No estimate'),
      ],
    );
  }
}

class _SelectedMuscleSummary extends StatelessWidget {
  final MuscleGroup? selected;
  final MuscleRecovery? state;
  final DateTime now;

  const _SelectedMuscleSummary({
    required this.selected,
    required this.state,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    if (selected == null) {
      return Text(
        'Tap any muscle to see it here.',
        style: OrangeTypography.rowSubtitle,
      );
    }

    final item = state;
    final hasEstimate = item != null && hasRecoveryEstimate(item);
    if (!hasEstimate) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${selected!.label}, no estimate yet',
            style: OrangeTypography.rowTitle,
          ),
          const SizedBox(height: 2),
          Text(
            'Tap any muscle to see it here.',
            style: OrangeTypography.rowSubtitle,
          ),
        ],
      );
    }

    final readyLine = formatReadyDay(item, now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${selected!.label}, ${item.recoveryPct.round()}% recovered',
          style: OrangeTypography.rowTitle,
        ),
        const SizedBox(height: 2),
        Text(
          '$readyLine. Tap any muscle to see it here.',
          style: OrangeTypography.rowSubtitle,
        ),
      ],
    );
  }
}

class _StillRecoveringRow extends StatelessWidget {
  final MuscleRecovery item;
  final DateTime now;

  const _StillRecoveringRow({required this.item, required this.now});

  @override
  Widget build(BuildContext context) {
    final pct = item.recoveryPct.round();
    final tier = recoveryTierFor(item);
    final barColor = colorForRecoveryTier(tier);
    final trained = formatTrainedDay(item.lastTrainedAt!, now);
    final trainedLine = item.lastRpe != null
        ? '$trained, effort ${item.lastRpe} of 10'
        : trained;
    final readyLine = formatReadyDay(item, now);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.muscleGroup.label,
                  style: OrangeTypography.rowTitle,
                ),
              ),
              const SizedBox(width: 8),
              Text('$pct%', style: OrangeTypography.rowValue),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            height: 6,
            decoration: BoxDecoration(
              color: OrangeColors.divider,
              borderRadius: BorderRadius.circular(3),
            ),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: (item.recoveryPct / 100.0).clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  color: barColor,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      trainedLine,
                      style: OrangeTypography.rowSubtitle,
                    ),
                  ),
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.5,
                    ),
                    child: Text(
                      readyLine,
                      style: OrangeTypography.rowSubtitle,
                      textAlign: TextAlign.right,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _NoEstimateCard extends StatelessWidget {
  final List<MuscleRecovery> muscles;
  final bool expanded;
  final VoidCallback onToggle;

  const _NoEstimateCard({
    required this.muscles,
    required this.expanded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final count = muscles.length;
    final title = '${pluralize(count, 'muscle')} without an estimate';
    final subtitle = count == 1
        ? 'Finish and rate a workout that trains it'
        : 'Finish and rate a workout that trains them';

    return OrangeCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: expanded,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onToggle,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: OrangeTypography.rowTitle),
                            const SizedBox(height: 2),
                            Text(subtitle, style: OrangeTypography.rowSubtitle),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        expanded ? Icons.expand_less : Icons.expand_more,
                        color: OrangeColors.textSecondary,
                        size: 22,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (expanded) ...[
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Divider(
                color: OrangeColors.divider,
                thickness: 1,
                height: 1,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Text(
                muscles.map((m) => m.muscleGroup.label).join(', '),
                style: OrangeTypography.bodyMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
