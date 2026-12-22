import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/utils/pluralize.dart';
import '../core/widgets/error_banner.dart';
import '../features/lifts/lift_logic.dart';
import '../features/workouts/workout_detail_logic.dart';
import '../features/workouts/workout_detail_providers.dart';
import '../features/workouts/workout_models.dart';
import '../features/workouts/workout_orange_widgets.dart';

class PastWorkoutScreen extends ConsumerWidget {
  final String workoutId;

  const PastWorkoutScreen({super.key, required this.workoutId});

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(workoutDetailProvider(workoutId));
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
                              workoutDetailProvider(workoutId),
                            ),
                          ),
                  ),
                ],
              );
            },
            data: (detail) => _WorkoutDetailBody(
              detail: detail,
              today: today,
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
  final VoidCallback onBack;

  const _WorkoutDetailBody({
    required this.detail,
    required this.today,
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
                      const SizedBox(height: 4),
                      for (var i = 0; i < summary.exercises.length; i++) ...[
                        if (i > 0)
                          const Divider(
                            color: OrangeColors.divider,
                            thickness: 1,
                            height: 1,
                          ),
                        _ExerciseRow(group: summary.exercises[i]),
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

  const _ExerciseRow({required this.group});

  @override
  Widget build(BuildContext context) {
    final valueText = group.isBodyweight
        ? pluralize(group.totalReps, 'rep')
        : '${formatVolume(group.totalVolumeKg)} kg';
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return ConstrainedBox(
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
                Text(group.exerciseName, style: OrangeTypography.rowTitle),
                const SizedBox(height: 2),
                Text(group.setsLabel, style: OrangeTypography.rowSubtitle),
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
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [info, const SizedBox(height: 8), trailing],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: info),
                const SizedBox(width: 12),
                trailing,
              ],
            );
          },
        ),
      ),
    );
  }
}
