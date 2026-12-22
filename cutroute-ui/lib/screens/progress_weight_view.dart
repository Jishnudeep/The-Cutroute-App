import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/metric_charts.dart';
import '../features/weight/weight_logic.dart';
import '../features/weight/weight_models.dart';
import '../features/weight/weight_providers.dart';
import '../features/workouts/workout_orange_widgets.dart';
import 'log_weight_sheet.dart';

class ProgressWeightView extends ConsumerStatefulWidget {
  const ProgressWeightView({super.key});

  @override
  ConsumerState<ProgressWeightView> createState() => _ProgressWeightViewState();
}

class _ProgressWeightViewState extends ConsumerState<ProgressWeightView> {
  WeightRange _range = WeightRange.days90;
  bool _showAllWeighIns = false;
  bool _openingAddTarget = false;
  bool _openingReviews = false;

  Future<void> _refresh() async {
    ref.invalidate(weightTrendProvider);
    ref.invalidate(latestWeightLogProvider);
    try {
      await ref.read(weightTrendProvider.future);
    } catch (_) {
      // Provider error state renders the ErrorBanner with retry.
    }
  }

  void _openLogWeightSheet() {
    showLogWeightSheet(context);
  }

  void _openAiReviews() {
    if (_openingReviews) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    _openingReviews = true;
    router.push('/ai-reviews');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openingReviews = false;
    });
  }

  Future<void> _openAddTarget() async {
    if (_openingAddTarget) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    _openingAddTarget = true;
    try {
      await router.push('/profile/details');
      if (!mounted) return;
      ref.invalidate(weightTrendProvider);
    } finally {
      _openingAddTarget = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final trendAsync = ref.watch(weightTrendProvider);
    final today = ref.watch(weightClockProvider)();
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return trendAsync.when(
      loading: () => _buildLoading(),
      error: (err, _) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          ErrorBanner(
            userMessageFor(err),
            onRetry: () => ref.invalidate(weightTrendProvider),
          ),
        ],
      ),
      data: (trend) {
        if (trend.isEmpty) {
          return RefreshIndicator(
            color: OrangeColors.accent,
            backgroundColor: OrangeColors.card,
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                _EmptyWeightCard(onLogWeight: _openLogWeightSheet),
                const SizedBox(height: 12),
                _ReviewWeekButton(onTap: _openAiReviews),
              ],
            ),
          );
        }

        final fabClearance =
            96.0 +
            (textScale > 1.2 ? 32.0 * (textScale - 1.0) : 0.0) +
            bottomInset;

        return Stack(
          children: [
            RefreshIndicator(
              color: OrangeColors.accent,
              backgroundColor: OrangeColors.card,
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(20, 0, 20, fabClearance),
                children: [
                  _WeightRangeChipRow(
                    selected: _range,
                    onSelect: (range) => setState(() => _range = range),
                  ),
                  const SizedBox(height: 12),
                  _WeightHeroCard(trend: trend, today: today),
                  _ProjectionReasonLine(
                    trend: trend,
                    today: today,
                    onAddTarget: _openAddTarget,
                  ),
                  const SizedBox(height: 12),
                  _ReviewWeekButton(onTap: _openAiReviews),
                  const SizedBox(height: 12),
                  _WeightTrendChartCard(
                    trend: trend,
                    range: _range,
                    today: today,
                  ),
                  const SizedBox(height: 12),
                  _TrendChangesCard(changes: trend.changes),
                  if (_hasYourNumbers(trend)) ...[
                    const SizedBox(height: 12),
                    _YourNumbersCard(trend: trend),
                  ],
                  const SizedBox(height: 12),
                  _WeighInsHistoryCard(
                    points: trend.points,
                    today: today,
                    showAll: _showAllWeighIns,
                    onToggleShowAll: () =>
                        setState(() => _showAllWeighIns = !_showAllWeighIns),
                  ),
                ],
              ),
            ),
            Positioned(
              right: 16,
              bottom: 16 + bottomInset,
              child: FloatingActionButton.extended(
                onPressed: _openLogWeightSheet,
                backgroundColor: OrangeColors.text,
                foregroundColor: OrangeColors.onAccent,
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                icon: const Icon(Icons.add),
                label: Text(
                  'Log weight',
                  style: OrangeTypography.rowTitle.copyWith(
                    color: OrangeColors.onAccent,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  bool _hasYourNumbers(WeightTrend trend) {
    return trend.average7dKg != null ||
        trend.weeklyRateKg != null ||
        trend.pace?.status != null;
  }

  Widget _buildLoading() {
    return ListView(
      key: const Key('weight-skeleton-loading'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: const [
        OrangeSkeletonCard(height: 148),
        SizedBox(height: 12),
        OrangeSkeletonCard(height: 240),
        SizedBox(height: 12),
        OrangeSkeletonCard(height: 168),
      ],
    );
  }
}

class _ReviewWeekButton extends StatelessWidget {
  final VoidCallback onTap;

  const _ReviewWeekButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: OrangeColors.text,
        backgroundColor: OrangeColors.card,
        side: const BorderSide(color: OrangeColors.outline, width: 1),
        minimumSize: const Size(double.infinity, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: onTap,
      child: Row(
        children: [
          const Icon(
            Icons.auto_awesome_outlined,
            size: 20,
            color: OrangeColors.accent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Review my week',
              style: OrangeTypography.rowTitle.copyWith(
                color: OrangeColors.text,
              ),
            ),
          ),
          const Icon(
            Icons.chevron_right,
            size: 20,
            color: OrangeColors.textSecondary,
          ),
        ],
      ),
    );
  }
}

class _EmptyWeightCard extends StatelessWidget {
  final VoidCallback onLogWeight;

  const _EmptyWeightCard({required this.onLogWeight});

  @override
  Widget build(BuildContext context) {
    return OrangeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text('No weigh-ins yet', style: OrangeTypography.cardTitle),
          ),
          const SizedBox(height: 6),
          Text(
            'Log your weight to see your trend.',
            style: OrangeTypography.cardSubtitle,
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
            onPressed: onLogWeight,
            child: const Text('Log weight'),
          ),
        ],
      ),
    );
  }
}

class _WeightRangeChipRow extends StatelessWidget {
  final WeightRange selected;
  final ValueChanged<WeightRange> onSelect;

  const _WeightRangeChipRow({required this.selected, required this.onSelect});

  Key _chipKey(WeightRange range) => switch (range) {
    WeightRange.days30 => const Key('weight-range-30'),
    WeightRange.days90 => const Key('weight-range-90'),
    WeightRange.all => const Key('weight-range-all'),
  };

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final range in WeightRange.values)
          Semantics(
            button: true,
            selected: range == selected,
            child: Material(
              key: _chipKey(range),
              color: range == selected ? OrangeColors.text : Colors.transparent,
              shape: StadiumBorder(
                side: BorderSide(
                  color: range == selected
                      ? OrangeColors.text
                      : OrangeColors.outline,
                  width: 1,
                ),
              ),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => onSelect(range),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: 48,
                    minWidth: 48,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Center(
                      widthFactor: 1.0,
                      child: Text(
                        range.label,
                        style: OrangeTypography.chip.copyWith(
                          color: range == selected
                              ? OrangeColors.onAccent
                              : OrangeColors.textSecondary,
                          fontWeight: range == selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _WeightHeroCard extends StatelessWidget {
  final WeightTrend trend;
  final DateTime today;

  const _WeightHeroCard({required this.trend, required this.today});

  @override
  Widget build(BuildContext context) {
    final stats = <OrangeHeroStat>[];
    if (trend.latestWeightKg != null && trend.latestDate != null) {
      stats.add(
        OrangeHeroStat(
          value: formatWeightKg(trend.latestWeightKg!),
          label: formatWeighInRelativeDay(trend.latestDate!, today),
        ),
      );
    }
    if (trend.targetWeightKg != null) {
      if (trend.targetReached) {
        stats.add(
          OrangeHeroStat(
            value: 'Reached',
            label: 'target ${formatTargetWeight(trend.targetWeightKg!)} kg',
          ),
        );
      } else if (trend.toTargetKg != null) {
        stats.add(
          OrangeHeroStat(
            value: formatWeightKg(trend.toTargetKg!),
            label: 'to target',
          ),
        );
      }
    }
    if (trend.projection.date != null) {
      stats.add(
        OrangeHeroStat(
          value: formatMonthYear(trend.projection.date!),
          label: 'at this pace',
        ),
      );
    }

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
          if (trend.trendKg != null)
            OrangeHeroNumber(text: formatWeightKg(trend.trendKg!)),
          const SizedBox(height: 6),
          Text(
            formatHeroTrendSubtitle(trend.weeklyRateKg),
            style: OrangeTypography.heroBody,
          ),
          if (stats.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(height: 1, color: OrangeColors.dividerOnAccent),
            const SizedBox(height: 12),
            OrangeHeroStatsRow(stats: stats),
          ],
        ],
      ),
    );
  }
}

class _ProjectionReasonLine extends StatelessWidget {
  final WeightTrend trend;
  final DateTime today;
  final VoidCallback onAddTarget;

  const _ProjectionReasonLine({
    required this.trend,
    required this.today,
    required this.onAddTarget,
  });

  @override
  Widget build(BuildContext context) {
    final text = formatProjectionReason(trend, today);
    if (text == null) return const SizedBox.shrink();

    final isNoTarget =
        trend.projection.reason == WeightProjectionReason.noTarget;

    return Padding(
      key: const Key('projection-reason-line'),
      padding: const EdgeInsets.only(top: 10, left: 4, right: 4),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Text(text, style: OrangeTypography.bodyMuted),
          if (isNoTarget)
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: OrangeColors.accent,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onPressed: onAddTarget,
              child: const Text('Add target'),
            ),
        ],
      ),
    );
  }
}

class _WeightTrendChartCard extends StatelessWidget {
  final WeightTrend trend;
  final WeightRange range;
  final DateTime today;

  const _WeightTrendChartCard({
    required this.trend,
    required this.range,
    required this.today,
  });

  @override
  Widget build(BuildContext context) {
    final inRange = filterWeightPoints(trend.points, range, today);
    final showTarget = isTargetVisibleOnChart(inRange, trend.targetWeightKg);
    final targetOffChart =
        inRange.isNotEmpty && trend.targetWeightKg != null && !showTarget;

    return OrangeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text('Weight trend', style: OrangeTypography.cardTitle),
          ),
          const SizedBox(height: 3),
          Text(
            'Dots are weigh-ins, the line smooths out daily swings',
            style: OrangeTypography.cardSubtitle,
          ),
          const SizedBox(height: 12),
          if (inRange.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No weigh-ins in the last ${range.label}.',
                style: OrangeTypography.bodyMuted,
              ),
            )
          else ...[
            WeightTrendChart(
              points: [
                for (final p in inRange)
                  WeightChartDatum(
                    date: p.date,
                    weightKg: p.weightKg,
                    trendKg: p.trendKg,
                  ),
              ],
              targetWeightKg: trend.targetWeightKg,
              showTargetLine: showTarget,
              semanticLabel: buildWeightChartSemanticLabel(
                range: range,
                points: inRange,
                weeklyRateKg: trend.weeklyRateKg,
                targetWeightKg: trend.targetWeightKg,
              ),
            ),
            if (targetOffChart) ...[
              const SizedBox(height: 8),
              Text(
                'Target ${formatTargetWeight(trend.targetWeightKg!)} kg is off this chart.',
                style: OrangeTypography.cardSubtitle,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _TrendChangesCard extends StatelessWidget {
  final List<WeightChange> changes;

  const _TrendChangesCard({required this.changes});

  @override
  Widget build(BuildContext context) {
    return OrangeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text('Trend change over', style: OrangeTypography.cardTitle),
          ),
          const SizedBox(height: 8),
          if (changes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Changes show after a week of weigh-ins.',
                style: OrangeTypography.bodyMuted,
              ),
            )
          else
            for (var i = 0; i < changes.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: OrangeColors.divider),
              _MetricRow(
                label: '${changes[i].days} days',
                value: formatSignedWeightChange(changes[i].changeKg),
              ),
            ],
        ],
      ),
    );
  }
}

class _YourNumbersCard extends StatelessWidget {
  final WeightTrend trend;

  const _YourNumbersCard({required this.trend});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    if (trend.average7dKg != null) {
      rows.add(
        _MetricRow(
          label: '7-day average',
          value: formatWeightKg(trend.average7dKg!),
        ),
      );
    }
    if (trend.weeklyRateKg != null) {
      rows.add(
        _MetricRow(
          label: 'Weekly rate, last 14 days',
          value: formatWeeklyRateValue(trend.weeklyRateKg!),
        ),
      );
    }
    final pace = trend.pace;
    if (pace != null && pace.status != null) {
      rows.add(
        _MetricRow(
          label: 'Against your plan',
          subtitle: formatPlannedRateSubtitle(pace.plannedWeeklyRateKg),
          value: formatPaceStatus(pace.status!),
        ),
      );
    }

    if (rows.isEmpty) return const SizedBox.shrink();

    return OrangeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text('Your numbers', style: OrangeTypography.cardTitle),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: OrangeColors.divider),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _WeighInsHistoryCard extends StatelessWidget {
  final List<WeightTrendPoint> points;
  final DateTime today;
  final bool showAll;
  final VoidCallback onToggleShowAll;

  const _WeighInsHistoryCard({
    required this.points,
    required this.today,
    required this.showAll,
    required this.onToggleShowAll,
  });

  @override
  Widget build(BuildContext context) {
    final newestFirst = points.reversed.toList();
    final visible = showAll ? newestFirst : newestFirst.take(10).toList();
    final hasMore = newestFirst.length > 10;

    return OrangeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text('Weigh-ins', style: OrangeTypography.cardTitle),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < visible.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: OrangeColors.divider),
            _MetricRow(
              label: formatWeighInRowDate(visible[i].date, today),
              value: formatWeightKg(visible[i].weightKg),
            ),
          ],
          if (hasMore) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  foregroundColor: OrangeColors.accent,
                ),
                onPressed: onToggleShowAll,
                child: Text(
                  showAll ? 'Show fewer' : 'Show all ${newestFirst.length}',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  final String label;
  final String? subtitle;
  final String value;

  const _MetricRow({required this.label, this.subtitle, required this.value});

  @override
  Widget build(BuildContext context) {
    final labelCol = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: OrangeTypography.body),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(subtitle!, style: OrangeTypography.rowSubtitle),
        ],
      ],
    );
    final valueText = Text(value, style: OrangeTypography.rowValue);

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final textScale = MediaQuery.textScalerOf(context).scale(1.0);
              if (textScale > 1.35 || constraints.maxWidth < 260) {
                return Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 4,
                  children: [labelCol, valueText],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: labelCol),
                  const SizedBox(width: 12),
                  valueText,
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
