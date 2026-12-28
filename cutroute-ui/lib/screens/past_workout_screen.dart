import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/utils/pluralize.dart';
import '../core/widgets/error_banner.dart';
import '../features/lifts/lift_logic.dart';
import '../features/workouts/active_workout_logic.dart';
import '../features/workouts/finished_workout_set_editor.dart';
import '../features/workouts/set_edit_sheet.dart';
import '../features/workouts/workout_detail_logic.dart';
import '../features/workouts/workout_detail_providers.dart';
import '../features/workouts/workout_models.dart';
import '../features/workouts/workout_orange_widgets.dart';

class PastWorkoutScreen extends ConsumerStatefulWidget {
  final String workoutId;

  const PastWorkoutScreen({super.key, required this.workoutId});

  @override
  ConsumerState<PastWorkoutScreen> createState() => _PastWorkoutScreenState();
}

class _PastWorkoutScreenState extends ConsumerState<PastWorkoutScreen> {
  final Set<String> _expandedExerciseIds = {};

  void _handleBack(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
    } else if (router != null) {
      router.go('/workouts');
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _toggleExercise(String exerciseId) {
    setState(() {
      if (!_expandedExerciseIds.add(exerciseId)) {
        _expandedExerciseIds.remove(exerciseId);
      }
    });
  }

  void _openEditSetSheet(WorkoutDetailSet set) {
    final container = ProviderScope.containerOf(context, listen: false);
    showSetEditSheet(
      context: context,
      setNumber: set.setNumber,
      exerciseName: set.exerciseName,
      initialWeightKg: set.weightKg,
      initialReps: set.reps,
      dropNumber: set.dropIndex > 0 ? set.dropIndex : null,
      onSave: (weightKg, reps) => updateFinishedWorkoutSet(
        container: container,
        workoutId: widget.workoutId,
        setId: set.id,
        exerciseId: set.exerciseId,
        weightKg: weightKg,
        reps: reps,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(workoutDetailProvider(widget.workoutId));
    final today = ref.watch(workoutsClockProvider)();

    return OrangeThemeScope(
      child: Scaffold(
        backgroundColor: OrangeColors.background,
        body: SafeArea(
          child: detailAsync.when(
            loading: () => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OrangeScreenHeader(
                  title: 'Workout',
                  onBack: () => _handleBack(context),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                    children: const [
                      OrangeSkeletonCard(height: 128),
                      SizedBox(height: 12),
                      OrangeSkeletonCard(height: 220),
                    ],
                  ),
                ),
              ],
            ),
            error: (err, _) {
              final isMissing = err is ApiException && err.statusCode == 404;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OrangeScreenHeader(
                    title: 'Workout',
                    onBack: () => _handleBack(context),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: isMissing
                        ? _NotFoundCard(
                            onBackToWorkouts: () {
                              final router = GoRouter.maybeOf(context);
                              if (router != null) {
                                router.go('/workouts');
                              } else {
                                Navigator.of(context).maybePop();
                              }
                            },
                          )
                        : ErrorBanner(
                            userMessageFor(err),
                            onRetry: () => ref.invalidate(
                              workoutDetailProvider(widget.workoutId),
                            ),
                          ),
                  ),
                ],
              );
            },
            data: (detail) => _WorkoutDetailBody(
              detail: detail,
              today: today,
              expandedExerciseIds: _expandedExerciseIds,
              onToggleExercise: _toggleExercise,
              onEditSet: _openEditSetSheet,
              onBack: () => _handleBack(context),
            ),
          ),
        ),
      ),
    );
  }
}

class _NotFoundCard extends StatelessWidget {
  final VoidCallback onBackToWorkouts;

  const _NotFoundCard({required this.onBackToWorkouts});

  @override
  Widget build(BuildContext context) {
    return OrangeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              'This workout is no longer here.',
              style: OrangeTypography.cardTitle,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: OrangeColors.text,
                foregroundColor: OrangeColors.onAccent,
                minimumSize: const Size(48, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              onPressed: onBackToWorkouts,
              child: const Text('Back to Workouts'),
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkoutDetailBody extends StatelessWidget {
  final WorkoutDetail detail;
  final DateTime today;
  final Set<String> expandedExerciseIds;
  final ValueChanged<String> onToggleExercise;
  final ValueChanged<WorkoutDetailSet> onEditSet;
  final VoidCallback onBack;

  const _WorkoutDetailBody({
    required this.detail,
    required this.today,
    required this.expandedExerciseIds,
    required this.onToggleExercise,
    required this.onEditSet,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final title =
        (detail.routineName != null && detail.routineName!.trim().isNotEmpty)
        ? detail.routineName!.trim()
        : 'Workout';
    final dateLine = formatWorkoutDateLine(
      detail.startTime,
      detail.endTime,
      today,
    );
    final summary = summarizeWorkoutDetail(detail);
    final note = detail.privateNote?.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OrangeScreenHeader(title: title, onBack: onBack),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            children: [
              Text(dateLine, style: OrangeTypography.bodyMuted),
              const SizedBox(height: 12),
              if (!summary.hasSets)
                OrangeCard(
                  child: Text(
                    'No sets were logged in this workout.',
                    style: OrangeTypography.body,
                  ),
                )
              else ...[
                _PastWorkoutHeroCard(summary: summary),
                const SizedBox(height: 12),
                OrangeCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Exercises',
                          style: OrangeTypography.cardTitle,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tap an exercise to fix its sets.',
                        style: OrangeTypography.cardSubtitle,
                      ),
                      const SizedBox(height: 4),
                      for (var i = 0; i < summary.exercises.length; i++) ...[
                        if (i > 0)
                          const Divider(
                            color: OrangeColors.divider,
                            thickness: 1,
                            height: 1,
                          ),
                        _ExerciseRow(
                          group: summary.exercises[i],
                          isExpanded: expandedExerciseIds.contains(
                            summary.exercises[i].exerciseId,
                          ),
                          onToggle: () =>
                              onToggleExercise(summary.exercises[i].exerciseId),
                          onEditSet: onEditSet,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (note != null && note.isNotEmpty) ...[
                const SizedBox(height: 12),
                OrangeCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.lock_outline,
                            size: 20,
                            color: OrangeColors.textSecondary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                'Your note',
                                style: OrangeTypography.cardTitle,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(note, style: OrangeTypography.body),
                      const SizedBox(height: 8),
                      Text(
                        'Only you can see this. It is never sent to AI reviews.',
                        style: OrangeTypography.cardSubtitle,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _PastWorkoutHeroCard extends StatelessWidget {
  final WorkoutDetailSummary summary;

  const _PastWorkoutHeroCard({required this.summary});

  @override
  Widget build(BuildContext context) {
    final stats = <OrangeHeroStat>[
      OrangeHeroStat(
        value: '${summary.setCount}',
        label: summary.setCount == 1 ? 'set' : 'sets',
      ),
      if (summary.durationMinutes != null)
        OrangeHeroStat(
          value: '${summary.durationMinutes} min',
          label: 'training',
        ),
      if (summary.hasFeedback && summary.effort != null)
        OrangeHeroStat(
          value: '${summary.effort} of 10',
          label: summary.effortCaption ?? 'effort',
        ),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: OrangeColors.accent,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OrangeHeroNumber(
            text: summary.isAllBodyweight
                ? pluralize(summary.totalReps, 'rep')
                : '${formatVolume(summary.totalVolumeKg)} kg',
            style: OrangeTypography.heroNumber,
          ),
          const SizedBox(height: 6),
          Text(
            summary.isAllBodyweight
                ? 'reps in this workout'
                : 'lifted in this workout',
            style: OrangeTypography.heroBody,
          ),
          const SizedBox(height: 14),
          Container(height: 1, color: OrangeColors.dividerOnAccent),
          const SizedBox(height: 12),
          OrangeHeroStatsRow(stats: stats),
        ],
      ),
    );
  }
}

class _ExerciseRow extends StatelessWidget {
  final WorkoutExerciseGroup group;
  final bool isExpanded;
  final VoidCallback onToggle;
  final ValueChanged<WorkoutDetailSet> onEditSet;

  const _ExerciseRow({
    required this.group,
    required this.isExpanded,
    required this.onToggle,
    required this.onEditSet,
  });

  @override
  Widget build(BuildContext context) {
    final valueText = group.isBodyweight
        ? pluralize(group.totalReps, 'rep')
        : '${formatVolume(group.totalVolumeKg)} kg';
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final superset = group.supersetLabel == null
        ? null
        : 'Superset ${group.supersetLabel}';
    final semanticParts = <String>[
      group.exerciseName,
      ?superset,
      group.spokenSetsLabel,
      valueText,
      if (group.isRecord) 'Best',
    ];

    final chevron = Icon(
      isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
      color: OrangeColors.textSecondary,
      size: 22,
    );

    final header = Semantics(
      key: Key('exercise-row-${group.exerciseId}'),
      container: true,
      button: true,
      expanded: isExpanded,
      excludeSemantics: true,
      label: semanticParts.join(', '),
      onTap: onToggle,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onToggle,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final stackTrailing =
                      textScale > 1.25 || constraints.maxWidth < 260;
                  final info = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.exerciseName,
                        style: OrangeTypography.rowTitle,
                      ),
                      const SizedBox(height: 2),
                      if (superset != null) ...[
                        Text(
                          superset,
                          style: OrangeTypography.rowSubtitle.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                      ],
                      Text(
                        group.setsLabel,
                        style: OrangeTypography.rowSubtitle,
                      ),
                    ],
                  );
                  final trailing = Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (group.isRecord) const OrangeBestBadge(),
                      Text(valueText, style: OrangeTypography.rowValue),
                    ],
                  );

                  if (stackTrailing) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              info,
                              const SizedBox(height: 8),
                              trailing,
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        chevron,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: info),
                      const SizedBox(width: 12),
                      trailing,
                      const SizedBox(width: 4),
                      chevron,
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    if (!isExpanded) {
      return header;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final set in group.sets)
                _EditableSetRow(set: set, onTap: () => onEditSet(set)),
            ],
          ),
        ),
      ],
    );
  }
}

class _EditableSetRow extends StatelessWidget {
  final WorkoutDetailSet set;
  final VoidCallback onTap;

  const _EditableSetRow({required this.set, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final display = formatSetDisplay(set.weightKg, set.reps);
    final spoken = formatSetSpoken(set.weightKg, set.reps);
    // A drop sits under its set, a step in.
    final isDrop = set.dropIndex > 0;
    final name = isDrop ? 'Drop ${set.dropIndex}' : 'Set ${set.setNumber}';
    final spokenName = isDrop
        ? 'Set ${set.setNumber}, drop ${set.dropIndex}'
        : name;

    return Semantics(
      key: Key('past-set-row-${set.id}'),
      container: true,
      button: true,
      excludeSemantics: true,
      label: '$spokenName, $spoken',
      onTapHint: 'edit this set',
      onTap: onTap,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsets.fromLTRB(isDrop ? 26 : 10, 8, 10, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          name,
                          style: OrangeTypography.rowSubtitle.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          display,
                          style: OrangeTypography.rowValue.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: OrangeColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
