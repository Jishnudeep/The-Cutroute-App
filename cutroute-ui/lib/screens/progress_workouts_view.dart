import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/utils/date_formatting.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/metric_charts.dart';
import '../features/lifts/lift_providers.dart';
import '../features/profile/profile_repository.dart';
import '../features/workouts/training_progress_logic.dart';
import '../features/workouts/workout_day_picker.dart';
import '../features/workouts/workout_detail_providers.dart';
import '../features/workouts/workout_models.dart';
import '../features/workouts/workout_orange_widgets.dart';
import '../features/workouts/workout_progress_providers.dart';

class ProgressWorkoutsView extends ConsumerStatefulWidget {
  const ProgressWorkoutsView({super.key});

  @override
  ConsumerState<ProgressWorkoutsView> createState() =>
      _ProgressWorkoutsViewState();
}

class _ProgressWorkoutsViewState extends ConsumerState<ProgressWorkoutsView> {
  TrainingRange _range = TrainingRange.twelveWeeks;
  WeeklyTotalMode _weeklyMode = WeeklyTotalMode.volume;
  StepsCardioMode _stepsMode = StepsCardioMode.steps;
  late DateTime _displayedMonth;
  bool _openingDay = false;
  bool _openingRoute = false;

  @override
  void initState() {
    super.initState();
    final now = ref.read(workoutsClockProvider)();
    _displayedMonth = DateTime(now.year, now.month);
  }

  void _invalidateAfterWorkoutChange() {
    ref.invalidate(workoutStatsProvider);
    ref.invalidate(
      workoutMonthCalendarProvider(formatYearMonth(_displayedMonth)),
    );
    ref.invalidate(liftsListProvider);
  }

  Future<void> _refresh() async {
    _invalidateAfterWorkoutChange();
    ref.invalidate(progressStepsHistoryProvider);
    ref.invalidate(progressCardioHistoryProvider);
    ref.invalidate(profileProvider);
    try {
      await ref.read(workoutStatsProvider.future);
    } catch (_) {
      // Error state renders ErrorBanner with retry.
    }
  }

  Future<void> _openWorkoutsTab() async {
    if (_openingRoute) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    _openingRoute = true;
    try {
      await router.push('/workouts');
      if (!mounted) return;
      _invalidateAfterWorkoutChange();
      ref.invalidate(progressStepsHistoryProvider);
      ref.invalidate(progressCardioHistoryProvider);
      ref.invalidate(profileProvider);
    } finally {
      _openingRoute = false;
    }
  }

  Future<void> _onDayTap(DateTime day) async {
    if (_openingDay || _openingRoute) return;
    setState(() => _openingDay = true);
    final monthWire = formatYearMonth(day);
    try {
      await openWorkoutForDay(
        context: context,
        ref: ref,
        day: day,
        month: monthWire,
        useOrangeTheme: true,
        onMissing: () {
          if (mounted) {
            ref.invalidate(workoutMonthCalendarProvider(monthWire));
            ref.invalidate(workoutStatsProvider);
          }
        },
        onOpenWorkout: (workoutId) async {
          if (_openingRoute) return;
          final router = GoRouter.maybeOf(context);
          if (router == null) return;
          _openingRoute = true;
          try {
            await router.push('/workout/$workoutId');
            if (!mounted) return;
            _invalidateAfterWorkoutChange();
          } finally {
            _openingRoute = false;
          }
        },
        onRetry: () {
          if (mounted) unawaited(_onDayTap(day));
        },
      );
    } finally {
      if (mounted) {
        setState(() => _openingDay = false);
      }
    }
  }

  void _stepMonth(int delta) {
    setState(() {
      _displayedMonth = DateTime(
        _displayedMonth.year,
        _displayedMonth.month + delta,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final statsAsync = ref.watch(workoutStatsProvider);
    final today = stripTime(ref.watch(workoutsClockProvider)());
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return statsAsync.when(
      loading: () => _buildLoading(bottomInset),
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
              onRetry: () => ref.invalidate(workoutStatsProvider),
            ),
            const SizedBox(height: 12),
            _StepsCardioCard(
              range: _range,
              mode: _stepsMode,
              today: today,
              onModeChanged: (m) => setState(() => _stepsMode = m),
            ),
          ],
        ),
      ),
      data: (stats) {
        final isEmpty = stats.firstWorkoutDate == null;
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
                  TrainingRange.fourWeeks => const Key('workouts-range-4w'),
                  TrainingRange.twelveWeeks => const Key('workouts-range-12w'),
                  TrainingRange.oneYear => const Key('workouts-range-1y'),
                },
                onSelect: (r) => setState(() => _range = r),
              ),
              const SizedBox(height: 12),
              if (isEmpty) ...[
                _EmptyWorkoutsCard(onGoToWorkouts: _openWorkoutsTab),
              ] else ...[
                _WorkoutsHeroCard(weeks: stats.weeks),
                const SizedBox(height: 12),
                _WeeklyTotalsCard(
                  allWeeks: stats.weeks,
                  firstWorkoutDate: stats.firstWorkoutDate,
                  range: _range,
                  mode: _weeklyMode,
                  onModeChanged: (m) => setState(() => _weeklyMode = m),
                ),
                const SizedBox(height: 12),
                _MusclesCard(muscles: stats.muscles),
                const SizedBox(height: 12),
                _WorkoutMonthGridCard(
                  displayedMonth: _displayedMonth,
                  today: today,
                  firstWorkoutDate: stats.firstWorkoutDate,
                  enabled: !_openingDay && !_openingRoute,
                  onPrevMonth: () => _stepMonth(-1),
                  onNextMonth: () => _stepMonth(1),
                  onDayTap: _onDayTap,
                ),
              ],
              const SizedBox(height: 12),
              _StepsCardioCard(
                range: _range,
                mode: _stepsMode,
                today: today,
                onModeChanged: (m) => setState(() => _stepsMode = m),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLoading(double bottomInset) {
    return ListView(
      key: const Key('workouts-skeleton-loading'),
      padding: EdgeInsets.fromLTRB(20, 4, 20, 32 + bottomInset),
      children: const [
        OrangeSkeletonCard(height: 148),
        SizedBox(height: 12),
        OrangeSkeletonCard(height: 220),
        SizedBox(height: 12),
        OrangeSkeletonCard(height: 220),
      ],
    );
  }
}

class _EmptyWorkoutsCard extends StatelessWidget {
  final VoidCallback onGoToWorkouts;

  const _EmptyWorkoutsCard({required this.onGoToWorkouts});

  @override
  Widget build(BuildContext context) {
    return OrangeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Log a workout to see your volume',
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
            onPressed: onGoToWorkouts,
            child: const Text('Go to Workouts'),
          ),
        ],
      ),
    );
  }
}

class _WorkoutsHeroCard extends StatelessWidget {
  final List<WorkoutWeekStats> weeks;

  const _WorkoutsHeroCard({required this.weeks});

  @override
  Widget build(BuildContext context) {
    final lastFull = lastFullWeek(weeks);
    final prev = weekBeforeLastFull(weeks);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: OrangeColors.accent,
        borderRadius: BorderRadius.circular(16),
      ),
      child: (lastFull == null || lastFull.sessions == 0)
          ? Text(
              'No workouts last week',
              style: OrangeTypography.cardTitle.copyWith(
                color: OrangeColors.onAccent,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OrangeHeroNumber(
                  text: '${formatCommaInt(lastFull.volumeKg.round())} kg',
                ),
                const SizedBox(height: 6),
                Text(
                  formatVolumeComparisonSubtitle(
                    lastFull: lastFull,
                    weekBefore: prev,
                  ),
                  style: OrangeTypography.heroBody,
                ),
                const SizedBox(height: 14),
                Container(height: 1, color: OrangeColors.dividerOnAccent),
                const SizedBox(height: 12),
                OrangeHeroStatsRow(
                  stats: [
                    OrangeHeroStat(
                      value: formatCommaInt(lastFull.sessions),
                      label: lastFull.sessions == 1 ? 'workout' : 'workouts',
                    ),
                    OrangeHeroStat(
                      value: formatCommaInt(lastFull.sets),
                      label: lastFull.sets == 1 ? 'set' : 'sets',
                    ),
                    OrangeHeroStat(
                      value: formatDurationHoursMinutes(lastFull.minutes),
                      label: 'training',
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _WeeklyTotalsCard extends StatelessWidget {
  final List<WorkoutWeekStats> allWeeks;
  final DateTime? firstWorkoutDate;
  final TrainingRange range;
  final WeeklyTotalMode mode;
  final ValueChanged<WeeklyTotalMode> onModeChanged;

  const _WeeklyTotalsCard({
    required this.allWeeks,
    required this.firstWorkoutDate,
    required this.range,
    required this.mode,
    required this.onModeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final sliced = sliceTrainingWeeks(allWeeks, range);
    final avg = computeWeeklyAverage(
      slicedWeeks: sliced,
      mode: mode,
      firstWorkoutDate: firstWorkoutDate,
    );
    final lastFullIdx = sliced.length >= 2 ? sliced.length - 2 : -1;
    final slots = [
      for (var i = 0; i < sliced.length; i++)
        MetricBarSlot(
          date: sliced[i].weekStart,
          value: toWeeklyPlotValue(weeklyModeValue(sliced[i], mode), mode),
          highlighted: i == lastFullIdx,
        ),
    ];
    final plotAvg = avg == null ? null : toWeeklyPlotValue(avg, mode);

    return OrangeCard(
      key: const Key('workouts-weekly-totals-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text('Weekly totals', style: OrangeTypography.cardTitle),
          ),
          const SizedBox(height: 12),
          OrangeChoiceChipRow<WeeklyTotalMode>(
            items: WeeklyTotalMode.values,
            selected: mode,
            labelOf: (m) => m.label,
            keyOf: (m) => Key('workouts-mode-${m.name}'),
            horizontalPadding: 14,
            onSelect: onModeChanged,
          ),
          const SizedBox(height: 12),
          if (avg != null) ...[
            Wrap(
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                MetricChartDashedLegend(
                  label: formatWeeklyTotalAverageLabel(avg, mode),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          MetricBarChart(
            slots: slots,
            showLatestLabel: false,
            labelHighlightedBar: true,
            lastAxisLabel: 'This week',
            targetValue: plotAvg,
            formatAxisValue: (v) => formatWeeklyTotalAxisValue(v, mode),
            formatLatestLabel: (v) => formatWeeklyTotalValue(
              mode == WeeklyTotalMode.time ? v * 60.0 : v,
              mode,
            ),
            semanticLabel: buildWeeklyTotalsSemanticLabel(
              slicedWeeks: sliced,
              mode: mode,
              range: range,
              average: avg,
            ),
            height: 164,
          ),
          const SizedBox(height: 8),
          Text(
            formatWeeklyTotalFootnote(mode),
            style: OrangeTypography.cardSubtitle,
          ),
        ],
      ),
    );
  }
}

class _MusclesCard extends StatelessWidget {
  final List<MuscleWeeklyVolume> muscles;

  const _MusclesCard({required this.muscles});

  @override
  Widget build(BuildContext context) {
    final hasAnyAverage = muscles.any((m) => m.avgSets4w != null);
    var maxValue = 1.0;
    for (final m in muscles) {
      if (m.sets7d > maxValue) maxValue = m.sets7d.toDouble();
      final avg = m.avgSets4w;
      if (avg != null && avg > maxValue) maxValue = avg;
    }

    return OrangeCard(
      key: const Key('workouts-muscles-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Sets per muscle, last 7 days',
              style: OrangeTypography.cardTitle,
            ),
          ),
          if (muscles.isEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'No sets in the last 7 days.',
              style: OrangeTypography.bodyMuted,
            ),
          ] else ...[
            if (hasAnyAverage) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 2, height: 14, color: OrangeColors.text),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'your usual week (4-week average)',
                      style: OrangeTypography.cardSubtitle,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            for (var i = 0; i < muscles.length; i++) ...[
              _MuscleBarRow(
                muscle: muscles[i],
                maxValue: maxValue,
                showTick: hasAnyAverage && muscles[i].avgSets4w != null,
              ),
              if (i < muscles.length - 1) const SizedBox(height: 10),
            ],
          ],
        ],
      ),
    );
  }
}

class _MuscleBarRow extends StatelessWidget {
  final MuscleWeeklyVolume muscle;
  final double maxValue;
  final bool showTick;

  const _MuscleBarRow({
    required this.muscle,
    required this.maxValue,
    required this.showTick,
  });

  @override
  Widget build(BuildContext context) {
    final label = formatMuscleLabel(muscle.muscleGroup);
    final valueText = formatCommaInt(muscle.sets7d);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final semantic = buildMuscleRowSemanticLabel(
      muscleGroup: muscle.muscleGroup,
      sets7d: muscle.sets7d,
      avgSets4w: muscle.avgSets4w,
    );

    Widget buildTrack() {
      return LayoutBuilder(
        builder: (context, constraints) {
          final trackWidth = math.max(1.0, constraints.maxWidth - 36.0);
          final fillFraction = (muscle.sets7d / maxValue).clamp(0.0, 1.0);
          final barWidth = trackWidth * fillFraction;
          final avg = muscle.avgSets4w;
          final tickFraction = (avg == null)
              ? 0.0
              : (avg / maxValue).clamp(0.0, 1.0);
          final tickLeft = (trackWidth * tickFraction)
              .clamp(0.0, math.max(0.0, trackWidth - 2.0))
              .toDouble();
          final valueLeft =
              math.max(barWidth, showTick ? tickLeft + 2.0 : 0.0) + 8.0;

          return SizedBox(
            height: 24,
            child: Stack(
              alignment: Alignment.centerLeft,
              clipBehavior: Clip.none,
              children: [
                if (barWidth > 0)
                  Positioned(
                    left: 0,
                    top: 5,
                    child: Container(
                      width: barWidth,
                      height: 14,
                      decoration: BoxDecoration(
                        color: OrangeColors.accent,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                if (showTick)
                  Positioned(
                    left: tickLeft - 1.5,
                    top: 1,
                    child: Container(
                      width: 5,
                      height: 22,
                      color: OrangeColors.card,
                      alignment: Alignment.center,
                      child: Container(
                        width: 2,
                        height: 22,
                        color: OrangeColors.text,
                      ),
                    ),
                  ),
                Positioned(
                  left: valueLeft.clamp(
                    0.0,
                    math.max(0.0, constraints.maxWidth - 28.0),
                  ),
                  child: Text(
                    valueText,
                    style: OrangeTypography.chartLatest,
                    maxLines: 1,
                    softWrap: false,
                  ),
                ),
              ],
            ),
          );
        },
      );
    }

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: semantic,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stack = textScale > 1.35 || constraints.maxWidth < 260;
          if (stack) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  children: [
                    Text(label, style: OrangeTypography.bodyMuted),
                    Text(valueText, style: OrangeTypography.chartLatest),
                  ],
                ),
                const SizedBox(height: 4),
                _StackedMuscleTrack(
                  sets7d: muscle.sets7d,
                  avgSets4w: muscle.avgSets4w,
                  maxValue: maxValue,
                  showTick: showTick,
                ),
              ],
            );
          }

          return Row(
            children: [
              SizedBox(
                width: 92,
                child: Text(
                  label,
                  style: OrangeTypography.cardSubtitle.copyWith(
                    color: OrangeColors.text,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: buildTrack()),
            ],
          );
        },
      ),
    );
  }
}

class _StackedMuscleTrack extends StatelessWidget {
  final int sets7d;
  final double? avgSets4w;
  final double maxValue;
  final bool showTick;

  const _StackedMuscleTrack({
    required this.sets7d,
    required this.avgSets4w,
    required this.maxValue,
    required this.showTick,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = math.max(1.0, constraints.maxWidth);
        final barWidth = w * (sets7d / maxValue).clamp(0.0, 1.0);
        final tickLeft = avgSets4w == null
            ? 0.0
            : (w * (avgSets4w! / maxValue).clamp(0.0, 1.0))
                  .clamp(0.0, math.max(0.0, w - 2.0))
                  .toDouble();
        return SizedBox(
          height: 22,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Container(
                width: w,
                height: 14,
                decoration: BoxDecoration(
                  color: OrangeColors.raised,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              if (barWidth > 0)
                Positioned(
                  left: 0,
                  child: Container(
                    width: barWidth,
                    height: 14,
                    decoration: BoxDecoration(
                      color: OrangeColors.accent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              if (showTick)
                Positioned(
                  left: tickLeft,
                  child: Container(
                    width: 2,
                    height: 22,
                    color: OrangeColors.text,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _WorkoutMonthGridCard extends ConsumerWidget {
  final DateTime displayedMonth;
  final DateTime today;
  final DateTime? firstWorkoutDate;
  final bool enabled;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;
  final ValueChanged<DateTime> onDayTap;

  const _WorkoutMonthGridCard({
    required this.displayedMonth,
    required this.today,
    required this.firstWorkoutDate,
    required this.enabled,
    required this.onPrevMonth,
    required this.onNextMonth,
    required this.onDayTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final monthWire = formatYearMonth(displayedMonth);
    final calendarAsync = ref.watch(workoutMonthCalendarProvider(monthWire));
    final canPrev = canGoPreviousMonth(displayedMonth, firstWorkoutDate);
    final canNext = canGoNextMonth(displayedMonth, today);
    final cells = buildMonthGridCells(displayedMonth);
    final rowCount = cells.length ~/ 7;

    return OrangeCard(
      key: const Key('workouts-month-grid-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    formatMonthTitle(displayedMonth, today),
                    style: OrangeTypography.cardTitle,
                  ),
                ),
              ),
              IconButton(
                key: const Key('calendar-prev-month'),
                tooltip: 'Previous month',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: canPrev ? onPrevMonth : null,
                icon: Icon(
                  Icons.chevron_left,
                  color: canPrev
                      ? OrangeColors.textSecondary
                      : OrangeColors.divider,
                ),
              ),
              IconButton(
                key: const Key('calendar-next-month'),
                tooltip: 'Next month',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: canNext ? onNextMonth : null,
                icon: Icon(
                  Icons.chevron_right,
                  color: canNext
                      ? OrangeColors.textSecondary
                      : OrangeColors.divider,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          calendarAsync.when(
            loading: () => const SizedBox(
              key: Key('workouts-calendar-loading'),
              height: 180,
              child: Center(
                child: CircularProgressIndicator(color: OrangeColors.accent),
              ),
            ),
            error: (err, _) => ErrorBanner(
              userMessageFor(err),
              onRetry: () =>
                  ref.invalidate(workoutMonthCalendarProvider(monthWire)),
            ),
            data: (dates) {
              final trainedDays = <int>{
                for (final d in dates)
                  if (d.year == displayedMonth.year &&
                      d.month == displayedMonth.month)
                    d.day,
              };
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ExcludeSemantics(
                    child: Row(
                      children: [
                        for (final label in const [
                          'M',
                          'T',
                          'W',
                          'T',
                          'F',
                          'S',
                          'S',
                        ])
                          Expanded(
                            child: Center(
                              child: Text(
                                label,
                                style: OrangeTypography.chartAxis,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (var r = 0; r < rowCount; r++)
                    Row(
                      children: [
                        for (var c = 0; c < 7; c++)
                          Expanded(
                            child: _CalendarCell(
                              day: cells[r * 7 + c],
                              today: today,
                              isTrained:
                                  cells[r * 7 + c] != null &&
                                  trainedDays.contains(cells[r * 7 + c]!.day),
                              enabled: enabled,
                              onTap: onDayTap,
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 10),
                  Text(
                    formatMonthFooter(
                      displayedMonth: displayedMonth,
                      today: today,
                      trainedCount: trainedDays.length,
                    ),
                    style: OrangeTypography.cardSubtitle,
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

class _CalendarCell extends StatelessWidget {
  final DateTime? day;
  final DateTime today;
  final bool isTrained;
  final bool enabled;
  final ValueChanged<DateTime> onTap;

  const _CalendarCell({
    required this.day,
    required this.today,
    required this.isTrained,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final d = day;
    if (d == null) {
      return const SizedBox(height: 48);
    }
    final isToday = stripTime(d) == stripTime(today);
    final circle = Container(
      width: 38,
      height: 38,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isTrained ? OrangeColors.accent : Colors.transparent,
        border: isToday ? Border.all(color: OrangeColors.text, width: 2) : null,
      ),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '${d.day}',
          maxLines: 1,
          softWrap: false,
          style: OrangeTypography.chartLatest.copyWith(
            fontSize: 13,
            fontWeight: isTrained || isToday
                ? FontWeight.w600
                : FontWeight.w400,
            color: isTrained
                ? OrangeColors.onAccent
                : (isToday ? OrangeColors.text : OrangeColors.textSecondary),
          ),
        ),
      ),
    );

    return Semantics(
      container: true,
      excludeSemantics: true,
      button: isTrained,
      enabled: isTrained ? enabled : null,
      label: formatCalendarDaySemanticLabel(d, isTrained: isTrained),
      hint: isToday ? 'Today' : null,
      onTap: isTrained && enabled ? () => onTap(d) : null,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: isTrained && enabled ? () => onTap(d) : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(child: circle),
        ),
      ),
    );
  }
}

class _StepsCardioCard extends ConsumerWidget {
  final TrainingRange range;
  final StepsCardioMode mode;
  final DateTime today;
  final ValueChanged<StepsCardioMode> onModeChanged;

  const _StepsCardioCard({
    required this.range,
    required this.mode,
    required this.today,
    required this.onModeChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stepsAsync = ref.watch(progressStepsHistoryProvider);
    final cardioAsync = ref.watch(progressCardioHistoryProvider);
    final stepGoal = ref.watch(profileProvider).value?.stepGoal;

    final activeAsync = mode == StepsCardioMode.steps
        ? stepsAsync
        : cardioAsync;

    return OrangeCard(
      key: const Key('workouts-steps-cardio-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text('Steps and cardio', style: OrangeTypography.cardTitle),
          ),
          const SizedBox(height: 12),
          OrangeChoiceChipRow<StepsCardioMode>(
            items: StepsCardioMode.values,
            selected: mode,
            labelOf: (m) => m.label,
            keyOf: (m) => Key('workouts-activity-${m.name}'),
            horizontalPadding: 14,
            onSelect: onModeChanged,
          ),
          const SizedBox(height: 12),
          activeAsync.when(
            loading: () => const SizedBox(
              key: Key('workouts-steps-cardio-loading'),
              height: 150,
              child: Center(
                child: CircularProgressIndicator(color: OrangeColors.accent),
              ),
            ),
            error: (err, _) => ErrorBanner(
              userMessageFor(err),
              onRetry: () {
                if (mode == StepsCardioMode.steps) {
                  ref.invalidate(progressStepsHistoryProvider);
                } else {
                  ref.invalidate(progressCardioHistoryProvider);
                }
              },
            ),
            data: (_) {
              final steps = stepsAsync.value ?? const [];
              final cardio = cardioAsync.value ?? const [];
              final slots = mode == StepsCardioMode.steps
                  ? buildWeeklyStepsSlots(
                      steps: steps,
                      today: today,
                      range: range,
                    )
                  : buildWeeklyCardioSlots(
                      sessions: cardio,
                      today: today,
                      range: range,
                    );
              final hasAnyInMode = slots.any((s) => s.value != null);
              if (!hasAnyInMode) {
                return Text(
                  'Log steps or cardio to see them here.',
                  style: OrangeTypography.bodyMuted,
                );
              }
              final showGoalLegend =
                  mode == StepsCardioMode.steps && stepGoal != null;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showGoalLegend) ...[
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        MetricChartDashedLegend(
                          label: 'goal ${formatCommaInt(stepGoal)}',
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  MetricBarChart(
                    slots: slots,
                    showLatestLabel: false,
                    lastAxisLabel: 'This week',
                    targetValue: showGoalLegend ? stepGoal.toDouble() : null,
                    formatAxisValue: (v) => mode == StepsCardioMode.steps
                        ? formatCompactNumber(v)
                        : formatCommaInt(v.round()),
                    formatLatestLabel: (v) => formatCommaInt(v.round()),
                    semanticLabel: buildStepsCardioSemanticLabel(
                      mode: mode,
                      range: range,
                      slots: slots,
                      stepGoal: mode == StepsCardioMode.steps ? stepGoal : null,
                    ),
                    height: 148,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    formatStepsCardioFooter(mode: mode, slots: slots),
                    style: OrangeTypography.cardSubtitle,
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
