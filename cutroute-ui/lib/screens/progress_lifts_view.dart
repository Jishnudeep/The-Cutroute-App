import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/utils/date_formatting.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/metric_charts.dart';
import '../features/lifts/lift_models.dart';
import '../features/lifts/lift_providers.dart';
import '../features/lifts/lifts_list_logic.dart';
import '../features/workouts/training_progress_logic.dart';
import '../features/workouts/workout_orange_widgets.dart';
import '../features/workouts/workout_progress_providers.dart';

class ProgressLiftsView extends ConsumerStatefulWidget {
  const ProgressLiftsView({super.key});

  @override
  ConsumerState<ProgressLiftsView> createState() => _ProgressLiftsViewState();
}

class _ProgressLiftsViewState extends ConsumerState<ProgressLiftsView> {
  TrainingRange _range = TrainingRange.twelveWeeks;
  bool _openingRoute = false;

  Future<void> _refresh() async {
    ref.invalidate(liftsListProvider);
    try {
      await ref.read(liftsListProvider.future);
    } catch (_) {
      // Error state renders ErrorBanner with retry.
    }
  }

  Future<void> _openWorkouts() async {
    if (_openingRoute) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    _openingRoute = true;
    try {
      await router.push('/workouts');
      if (!mounted) return;
      ref.invalidate(liftsListProvider);
      ref.invalidate(workoutStatsProvider);
    } finally {
      _openingRoute = false;
    }
  }

  Future<void> _openLift(LiftListItem item) async {
    if (_openingRoute) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    _openingRoute = true;
    try {
      await router.push('/lifts/${item.exerciseId}', extra: item.name);
      if (!mounted) return;
      ref.invalidate(liftsListProvider);
    } finally {
      _openingRoute = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final liftsAsync = ref.watch(liftsListProvider);
    final today = stripTime(ref.watch(liftsClockProvider)());
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return liftsAsync.when(
      loading: () => ListView(
        key: const Key('lifts-skeleton-loading'),
        padding: EdgeInsets.fromLTRB(20, 4, 20, 32 + bottomInset),
        children: const [OrangeSkeletonCard(height: 260)],
      ),
      error: (err, _) => RefreshIndicator(
        color: OrangeColors.accent,
        backgroundColor: OrangeColors.card,
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(20, 4, 20, 32 + bottomInset),
          children: [
            ErrorBanner(
              userMessageFor(err),
              onRetry: () => ref.invalidate(liftsListProvider),
            ),
          ],
        ),
      ),
      data: (items) {
        if (items.isEmpty) {
          return RefreshIndicator(
            color: OrangeColors.accent,
            backgroundColor: OrangeColors.card,
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(20, 4, 20, 32 + bottomInset),
              children: [
                OrangeCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Log a workout to see your lifts',
                          style: OrangeTypography.cardTitle,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: OrangeColors.accent,
                          foregroundColor: OrangeColors.onAccent,
                          minimumSize: const Size(48, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _openWorkouts,
                        child: const Text('Go to Workouts'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return RefreshIndicator(
          color: OrangeColors.accent,
          backgroundColor: OrangeColors.card,
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(20, 0, 20, 32 + bottomInset),
            children: [
              OrangeChoiceChipRow<TrainingRange>(
                items: TrainingRange.values,
                selected: _range,
                labelOf: (r) => r.label,
                keyOf: (r) => switch (r) {
                  TrainingRange.fourWeeks => const Key('lifts-range-4w'),
                  TrainingRange.twelveWeeks => const Key('lifts-range-12w'),
                  TrainingRange.oneYear => const Key('lifts-range-1y'),
                },
                onSelect: (r) => setState(() => _range = r),
              ),
              const SizedBox(height: 12),
              OrangeCard(
                key: const Key('lifts-list-card'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Heaviest weight, latest session',
                        style: OrangeTypography.cardTitle,
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (var i = 0; i < items.length; i++) ...[
                      _LiftRow(
                        item: items[i],
                        summary: summarizeLiftListItem(items[i], _range, today),
                        onTap: () => _openLift(items[i]),
                      ),
                      if (i < items.length - 1)
                        const Divider(height: 1, color: OrangeColors.divider),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LiftRow extends StatelessWidget {
  final LiftListItem item;
  final LiftListRowSummary summary;
  final VoidCallback onTap;

  const _LiftRow({
    required this.item,
    required this.summary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final chartPoints = [
      for (final p in summary.pointsInRange)
        MetricChartPoint(
          date: p.localDate,
          value: item.bodyweight ? p.topReps.toDouble() : p.topWeightKg,
        ),
    ];
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return Semantics(
      container: true,
      button: true,
      excludeSemantics: true,
      label: summary.semanticLabel,
      onTap: onTap,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('lift-row-${item.exerciseId}'),
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 68),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final stack = textScale > 1.3 || constraints.maxWidth < 270;
                  if (stack) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            Text(item.name, style: OrangeTypography.rowTitle),
                            if (summary.valueLabel.isNotEmpty)
                              Text(
                                summary.valueLabel,
                                style: OrangeTypography.rowValue,
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          summary.changeLabel,
                          style: OrangeTypography.rowSubtitle,
                        ),
                        if (summary.hasSparkline) ...[
                          const SizedBox(height: 10),
                          LiftSparkline(
                            points: chartPoints,
                            width: mathMin(constraints.maxWidth, 160),
                            height: 28,
                          ),
                        ],
                      ],
                    );
                  }

                  return Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(item.name, style: OrangeTypography.rowTitle),
                            const SizedBox(height: 2),
                            Text(
                              summary.changeLabel,
                              style: OrangeTypography.rowSubtitle,
                            ),
                          ],
                        ),
                      ),
                      if (summary.hasSparkline) ...[
                        const SizedBox(width: 12),
                        LiftSparkline(
                          points: chartPoints,
                          width: 80,
                          height: 32,
                        ),
                      ],
                      if (summary.valueLabel.isNotEmpty) ...[
                        const SizedBox(width: 12),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 64),
                          child: Text(
                            summary.valueLabel,
                            style: OrangeTypography.rowValue,
                            textAlign: TextAlign.right,
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

double mathMin(double a, double b) => a < b ? a : b;
