import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/utils/pluralize.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/metric_charts.dart';
import '../features/lifts/lift_logic.dart';
import '../features/lifts/lift_models.dart';
import '../features/lifts/lift_providers.dart';
import '../features/workouts/workout_orange_widgets.dart';

class LiftDetailScreen extends ConsumerStatefulWidget {
  final String exerciseId;
  final String exerciseName;

  const LiftDetailScreen({
    super.key,
    required this.exerciseId,
    required this.exerciseName,
  });

  @override
  ConsumerState<LiftDetailScreen> createState() => _LiftDetailScreenState();
}

class _LiftDetailScreenState extends ConsumerState<LiftDetailScreen> {
  LiftRange _range = LiftRange.twelveWeeks;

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

  @override
  Widget build(BuildContext context) {
    final historyAsync = ref.watch(liftHistoryProvider(widget.exerciseId));
    final today = ref.watch(liftsClockProvider)();

    return OrangeThemeScope(
      child: Scaffold(
        backgroundColor: OrangeColors.background,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OrangeScreenHeader(
                title: widget.exerciseName,
                onBack: _handleBack,
              ),
              Expanded(
                child: historyAsync.when(
                  loading: () => _buildLoading(),
                  error: (err, _) => Padding(
                    padding: const EdgeInsets.all(20),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ErrorBanner(
                        userMessageFor(err),
                        onRetry: () => ref.invalidate(
                          liftHistoryProvider(widget.exerciseId),
                        ),
                      ),
                    ),
                  ),
                  data: (allPoints) => _buildContent(allPoints, today),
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
        OrangeSkeletonCard(height: 128),
        SizedBox(height: 12),
        OrangeSkeletonCard(height: 200),
        SizedBox(height: 12),
        OrangeSkeletonCard(height: 180),
      ],
    );
  }

  Widget _buildContent(List<LiftHistoryPoint> allPoints, DateTime today) {
    if (allPoints.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          OrangeCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Log a workout to see your lifts',
                  style: OrangeTypography.cardTitle,
                ),
                const SizedBox(height: 6),
                Text(
                  'Once you finish a workout with this exercise, your charts and recent sets will show up here.',
                  style: OrangeTypography.cardSubtitle,
                ),
              ],
            ),
          ),
        ],
      );
    }

    final inRange = filterPointsByRange(allPoints, _range, today);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        _RangeChipRow(
          selected: _range,
          onSelect: (range) => setState(() => _range = range),
        ),
        const SizedBox(height: 12),
        if (inRange.isEmpty)
          OrangeCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No sessions in the last ${_range.label}.',
                  style: OrangeTypography.cardTitle,
                ),
                const SizedBox(height: 6),
                Text(
                  'Pick a longer range above to see older sessions for this exercise.',
                  style: OrangeTypography.cardSubtitle,
                ),
              ],
            ),
          )
        else ...[
          _buildLoadedRange(inRange, today),
        ],
      ],
    );
  }

  Widget _buildLoadedRange(List<LiftHistoryPoint> inRange, DateTime today) {
    final summary = summarizeLiftRange(inRange, today);
    final recent = inRange.reversed.take(10).toList();

    final firstLineVal = summary.isBodyweight
        ? '${inRange.first.topReps} reps'
        : '${formatWeight(inRange.first.topWeightKg)} kg';
    final latestLineVal = summary.isBodyweight
        ? '${inRange.last.topReps} reps'
        : '${formatWeight(inRange.last.topWeightKg)} kg';
    final firstBarVal = summary.isBodyweight
        ? '${sessionTotalReps(inRange.first.sets)} reps'
        : '${formatVolume(inRange.first.volumeKg)} kg';
    final latestBarVal = summary.isBodyweight
        ? '${sessionTotalReps(inRange.last.sets)} reps'
        : '${formatVolume(inRange.last.volumeKg)} kg';
    final sessionWord = pluralize(inRange.length, 'session');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LeadHeroCard(summary: summary),
        const SizedBox(height: 12),
        OrangeCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  summary.isBodyweight
                      ? 'Most reps in a set'
                      : 'Heaviest weight',
                  style: OrangeTypography.cardTitle,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                summary.isBodyweight
                    ? 'Top set each session, in reps'
                    : 'Top set each session, in kg',
                style: OrangeTypography.cardSubtitle,
              ),
              const SizedBox(height: 12),
              MetricLineChart(
                points: [
                  for (final p in inRange)
                    MetricChartPoint(
                      date: p.localDate,
                      value: summary.isBodyweight
                          ? p.topReps.toDouble()
                          : p.topWeightKg,
                    ),
                ],
                formatAxisValue: (v) => summary.isBodyweight
                    ? v.round().toString()
                    : formatWeight(v),
                formatLatestLabel: (v) => summary.isBodyweight
                    ? pluralize(v.round(), 'rep')
                    : '${formatWeight(v)} kg',
                semanticLabel: summary.isBodyweight
                    ? 'Most reps in a set, $sessionWord, from $firstLineVal to $latestLineVal.'
                    : 'Heaviest weight, $sessionWord, from $firstLineVal to $latestLineVal.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OrangeCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  summary.isBodyweight ? 'Total reps' : 'Volume',
                  style: OrangeTypography.cardTitle,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                summary.isBodyweight
                    ? 'All sets added up, in reps'
                    : 'Weight × reps each session, in kg',
                style: OrangeTypography.cardSubtitle,
              ),
              const SizedBox(height: 12),
              MetricBarChart(
                points: [
                  for (final p in inRange)
                    MetricChartPoint(
                      date: p.localDate,
                      value: summary.isBodyweight
                          ? sessionTotalReps(p.sets).toDouble()
                          : p.volumeKg,
                    ),
                ],
                formatAxisValue: (v) => formatVolume(v),
                formatLatestLabel: (v) => formatVolume(v),
                semanticLabel: summary.isBodyweight
                    ? 'Total reps, $sessionWord, from $firstBarVal to $latestBarVal.'
                    : 'Volume, $sessionWord, from $firstBarVal to $latestBarVal.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OrangeCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Recent sessions',
                  style: OrangeTypography.cardTitle,
                ),
              ),
              const SizedBox(height: 4),
              for (var i = 0; i < recent.length; i++) ...[
                if (i > 0)
                  const Divider(
                    color: OrangeColors.divider,
                    thickness: 1,
                    height: 1,
                  ),
                _RecentSessionRow(
                  point: recent[i],
                  isBodyweight: summary.isBodyweight,
                  today: today,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RangeChipRow extends StatelessWidget {
  final LiftRange selected;
  final ValueChanged<LiftRange> onSelect;

  const _RangeChipRow({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final range in LiftRange.values)
          _RangeChip(
            label: range.label,
            isSelected: range == selected,
            onTap: () => onSelect(range),
          ),
      ],
    );
  }
}

class _RangeChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _RangeChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isSelected,
      child: Material(
        color: isSelected ? OrangeColors.text : Colors.transparent,
        shape: StadiumBorder(
          side: BorderSide(
            color: isSelected ? OrangeColors.text : OrangeColors.outline,
            width: 1,
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Center(
                widthFactor: 1.0,
                child: Text(
                  label,
                  style: OrangeTypography.chip.copyWith(
                    color: isSelected
                        ? OrangeColors.onAccent
                        : OrangeColors.textSecondary,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LeadHeroCard extends StatelessWidget {
  final LiftLeadSummary summary;

  const _LeadHeroCard({required this.summary});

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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OrangeHeroNumber(
            text: summary.isBodyweight
                ? pluralize(summary.mostRepsInSet, 'rep')
                : '${formatVolume(summary.bestEst1rmWholeKg.toDouble())} kg',
            style: OrangeTypography.heroNumber,
          ),
          const SizedBox(height: 6),
          Text(summary.leadSubtitle, style: OrangeTypography.heroBody),
          const SizedBox(height: 14),
          Container(height: 1, color: OrangeColors.dividerOnAccent),
          const SizedBox(height: 12),
          OrangeHeroStatsRow(
            stats: summary.isBodyweight
                ? [
                    OrangeHeroStat(
                      value: pluralize(summary.mostRepsInSession, 'rep'),
                      label: 'most in a session',
                    ),
                    OrangeHeroStat(
                      value: '${summary.sessionCount}',
                      label: summary.sessionCount == 1 ? 'session' : 'sessions',
                    ),
                  ]
                : [
                    OrangeHeroStat(
                      value: '${formatWeight(summary.heaviestWeightKg)} kg',
                      label: 'heaviest',
                    ),
                    OrangeHeroStat(
                      value: '${formatVolume(summary.mostVolumeKg)} kg',
                      label: 'most volume',
                    ),
                    OrangeHeroStat(
                      value: '${summary.sessionCount}',
                      label: summary.sessionCount == 1 ? 'session' : 'sessions',
                    ),
                  ],
          ),
        ],
      ),
    );
  }
}

class _RecentSessionRow extends StatelessWidget {
  final LiftHistoryPoint point;
  final bool isBodyweight;
  final DateTime today;

  const _RecentSessionRow({
    required this.point,
    required this.isBodyweight,
    required this.today,
  });

  @override
  Widget build(BuildContext context) {
    final setsText = formatSetGroups(point.sets, isBodyweight: isBodyweight);
    final spokenSets = formatSetGroupsSpoken(
      point.sets,
      isBodyweight: isBodyweight,
    );
    final dateText = formatDayMonth(point.localDate, today);
    final totalText = isBodyweight
        ? '${pluralize(sessionTotalReps(point.sets), 'rep')} in total'
        : '${formatVolume(point.volumeKg)} kg in total';

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    setsText,
                    semanticsLabel: spokenSets,
                    style: OrangeTypography.rowTitle,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$dateText, $totalText',
                    style: OrangeTypography.rowSubtitle,
                  ),
                ],
              ),
            ),
            if (point.isPr) ...[
              const SizedBox(width: 12),
              const OrangeBestBadge(),
            ],
          ],
        ),
      ),
    );
  }
}
