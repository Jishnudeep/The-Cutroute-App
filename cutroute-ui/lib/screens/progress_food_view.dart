import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/utils/date_formatting.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/metric_charts.dart';
import '../features/nutrition/food_progress_logic.dart';
import '../features/nutrition/nutrition_providers.dart';
import '../features/profile/profile_models.dart';
import '../features/profile/profile_repository.dart';
import '../features/weight/weight_providers.dart';
import '../features/workouts/workout_orange_widgets.dart';

class ProgressFoodView extends ConsumerStatefulWidget {
  const ProgressFoodView({super.key});

  @override
  ConsumerState<ProgressFoodView> createState() => _ProgressFoodViewState();
}

class _ProgressFoodViewState extends ConsumerState<ProgressFoodView> {
  FoodRange _range = FoodRange.weeks4;
  bool _openingTargets = false;
  bool _openingNutrition = false;

  Future<void> _refresh() async {
    ref.invalidate(dailyMealsProvider);
    ref.invalidate(profileProvider);
    ref.invalidate(weightTrendProvider);
    try {
      await ref.read(dailyMealsProvider.future);
    } catch (_) {
      // Provider error state renders the ErrorBanner with retry.
    }
  }

  Future<void> _openDailyTargets() async {
    if (_openingTargets) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    _openingTargets = true;
    try {
      await router.push('/daily-targets');
      if (!mounted) return;
      ref.invalidate(profileProvider);
      ref.invalidate(weightTrendProvider);
    } finally {
      _openingTargets = false;
    }
  }

  Future<void> _openNutrition() async {
    if (_openingNutrition) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    _openingNutrition = true;
    try {
      await router.push('/nutrition');
      if (!mounted) return;
      ref.invalidate(dailyMealsProvider);
      ref.invalidate(profileProvider);
      ref.invalidate(weightTrendProvider);
    } finally {
      _openingNutrition = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dailyAsync = ref.watch(dailyMealsProvider);
    final profileAsync = ref.watch(profileProvider);
    final trendAsync = ref.watch(weightTrendProvider);
    final today = stripTime(ref.watch(nutritionClockProvider)());
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final Profile? profile = profileAsync.value;
    final bool targetsFailed = profileAsync.hasError;
    final bool showSetTargets =
        profileAsync.hasValue && !hasAnyTargets(profile);
    final double? weeklyRateKg = trendAsync.value?.weeklyRateKg;

    return dailyAsync.when(
      loading: () => _buildLoading(),
      error: (err, _) => RefreshIndicator(
        color: OrangeColors.accent,
        backgroundColor: OrangeColors.card,
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            ErrorBanner(
              userMessageFor(err),
              onRetry: () => ref.invalidate(dailyMealsProvider),
            ),
          ],
        ),
      ),
      data: (allDays) {
        final pastDays = excludeTodayAndFuture(allDays, today);
        if (pastDays.isEmpty) {
          return RefreshIndicator(
            color: OrangeColors.accent,
            backgroundColor: OrangeColors.card,
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                _EmptyFoodCard(
                  onlyToday: hasMealsToday(allDays, today),
                  onGoToNutrition: _openNutrition,
                ),
              ],
            ),
          );
        }

        final last7 = computeFoodLast7Summary(pastDays, today);
        final calorieSlots = buildFoodChartSlots(
          allDays: pastDays,
          today: today,
          range: _range,
          selector: (d) => d.calories.toDouble(),
        );
        final proteinSlots = buildFoodChartSlots(
          allDays: pastDays,
          today: today,
          range: _range,
          selector: (d) => d.proteinG,
        );

        return RefreshIndicator(
          color: OrangeColors.accent,
          backgroundColor: OrangeColors.card,
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(20, 0, 20, 32 + bottomInset),
            children: [
              _FoodRangeChipRow(
                selected: _range,
                onSelect: (range) => setState(() => _range = range),
              ),
              const SizedBox(height: 12),
              _FoodHeroCard(
                last7: last7,
                calorieTarget: profile?.dailyCalorieTarget,
                weeklyRateKg: weeklyRateKg,
                showSetTargets: showSetTargets,
                onSetTargets: _openDailyTargets,
              ),
              if (targetsFailed)
                _TargetsErrorLine(
                  onRetry: () => ref.invalidate(profileProvider),
                ),
              const SizedBox(height: 12),
              _FoodChartCard(
                key: const Key('food-calories-chart'),
                title: 'Calories',
                range: _range,
                slots: calorieSlots,
                target: profile?.dailyCalorieTarget,
                targetLabel: profile?.dailyCalorieTarget == null
                    ? null
                    : formatCalorieTargetLabel(profile!.dailyCalorieTarget!),
                unit: 'kcal',
                footnote:
                    'A gap means nothing was logged. Gaps are left out of averages.',
              ),
              const SizedBox(height: 12),
              _FoodChartCard(
                key: const Key('food-protein-chart'),
                title: 'Protein',
                range: _range,
                slots: proteinSlots,
                target: profile?.dailyProteinTargetG,
                targetLabel: profile?.dailyProteinTargetG == null
                    ? null
                    : formatGramTargetLabel(profile!.dailyProteinTargetG!),
                unit: 'g',
              ),
              if (last7 != null) ...[
                const SizedBox(height: 12),
                _DailyAverageCard(summary: last7, profile: profile),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildLoading() {
    return ListView(
      key: const Key('food-skeleton-loading'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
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

class _EmptyFoodCard extends StatelessWidget {
  final bool onlyToday;
  final VoidCallback onGoToNutrition;

  const _EmptyFoodCard({
    required this.onlyToday,
    required this.onGoToNutrition,
  });

  @override
  Widget build(BuildContext context) {
    return OrangeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              onlyToday
                  ? 'Your averages start tomorrow'
                  : 'Log a meal to see your averages',
              style: OrangeTypography.cardTitle,
            ),
          ),
          if (onlyToday) ...[
            const SizedBox(height: 6),
            Text(
              "Today isn't finished, so it isn't counted yet.",
              style: OrangeTypography.cardSubtitle,
            ),
          ],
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
            onPressed: onGoToNutrition,
            child: const Text('Go to Nutrition'),
          ),
        ],
      ),
    );
  }
}

class _FoodRangeChipRow extends StatelessWidget {
  final FoodRange selected;
  final ValueChanged<FoodRange> onSelect;

  const _FoodRangeChipRow({required this.selected, required this.onSelect});

  Key _chipKey(FoodRange range) => switch (range) {
    FoodRange.weeks4 => const Key('food-range-4w'),
    FoodRange.weeks12 => const Key('food-range-12w'),
    FoodRange.year1 => const Key('food-range-1y'),
  };

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final range in FoodRange.values)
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

class _FoodHeroCard extends StatelessWidget {
  final FoodLast7Summary? last7;
  final int? calorieTarget;
  final double? weeklyRateKg;
  final bool showSetTargets;
  final VoidCallback onSetTargets;

  const _FoodHeroCard({
    required this.last7,
    required this.calorieTarget,
    required this.weeklyRateKg,
    required this.showSetTargets,
    required this.onSetTargets,
  });

  @override
  Widget build(BuildContext context) {
    final summary = last7;
    final stats = <OrangeHeroStat>[];
    if (summary != null) {
      stats.add(
        OrangeHeroStat(
          value: '${formatCommaInt(summary.avgProteinG)} g',
          label: 'protein a day',
        ),
      );
      stats.add(
        OrangeHeroStat(
          value: '${summary.daysLogged} of 7',
          label: 'days logged',
        ),
      );
      if (weeklyRateKg != null) {
        stats.add(
          OrangeHeroStat(
            value: formatFoodWeightTrend(weeklyRateKg!),
            label: 'weight trend a week',
          ),
        );
      }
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
          if (summary == null)
            Text(
              'Nothing logged in the last 7 days',
              style: OrangeTypography.cardTitle.copyWith(
                color: OrangeColors.onAccent,
              ),
            )
          else ...[
            OrangeHeroNumber(
              text: '${formatCommaInt(summary.avgCalories)} kcal',
            ),
            const SizedBox(height: 6),
            Text(
              formatHeroCaloriesSubtitle(summary.avgCalories, calorieTarget),
              style: OrangeTypography.heroBody,
            ),
            const SizedBox(height: 14),
            Container(height: 1, color: OrangeColors.dividerOnAccent),
            const SizedBox(height: 12),
            OrangeHeroStatsRow(stats: stats),
          ],
          if (showSetTargets) ...[
            const SizedBox(height: 14),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: OrangeColors.onAccent,
                foregroundColor: OrangeColors.text,
                minimumSize: const Size(48, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: onSetTargets,
              child: const Text('Set your daily targets'),
            ),
          ],
        ],
      ),
    );
  }
}

class _TargetsErrorLine extends StatelessWidget {
  final VoidCallback onRetry;

  const _TargetsErrorLine({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Padding(
        key: const Key('food-targets-error'),
        padding: const EdgeInsets.only(top: 10, left: 4, right: 4),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(
              "Couldn't load your targets",
              style: OrangeTypography.bodyMuted.copyWith(
                color: OrangeColors.error,
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: OrangeColors.accent,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _FoodChartCard extends StatelessWidget {
  final String title;
  final FoodRange range;
  final List<MetricBarSlot> slots;
  final int? target;
  final String? targetLabel;
  final String unit;
  final String? footnote;

  const _FoodChartCard({
    super.key,
    required this.title,
    required this.range,
    required this.slots,
    required this.target,
    required this.targetLabel,
    required this.unit,
    this.footnote,
  });

  @override
  Widget build(BuildContext context) {
    final hasData = slots.any((s) => s.value != null);
    final highlightLabel = range == FoodRange.weeks4
        ? 'last 7 days'
        : 'last full week';
    final otherLabel = range == FoodRange.weeks4 ? 'earlier' : 'other weeks';

    return OrangeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: OrangeTypography.cardTitle),
          ),
          if (!hasData) ...[
            const SizedBox(height: 12),
            Text(
              formatFoodNoDataForRange(range),
              style: OrangeTypography.bodyMuted,
            ),
          ] else ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _LegendItem(color: OrangeColors.accent, label: highlightLabel),
                _LegendItem(color: OrangeColors.outline, label: otherLabel),
                if (target != null && targetLabel != null)
                  MetricChartDashedLegend(label: targetLabel!),
              ],
            ),
            const SizedBox(height: 12),
            MetricBarChart(
              slots: slots,
              showLatestLabel: false,
              targetValue: target?.toDouble(),
              formatAxisValue: (v) => formatCommaInt(v.round()),
              formatLatestLabel: (v) => formatCommaInt(v.round()),
              semanticLabel: buildFoodChartSemanticLabel(
                metricName: title,
                range: range,
                slots: slots,
                target: target,
                unit: unit,
              ),
              height: 158,
            ),
            if (footnote != null) ...[
              const SizedBox(height: 8),
              Text(footnote!, style: OrangeTypography.cardSubtitle),
            ],
          ],
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendItem({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: OrangeTypography.cardSubtitle),
      ],
    );
  }
}

class _DailyAverageCard extends StatelessWidget {
  final FoodLast7Summary summary;
  final Profile? profile;

  const _DailyAverageCard({required this.summary, required this.profile});

  @override
  Widget build(BuildContext context) {
    final proteinTarget = profile?.dailyProteinTargetG;
    final carbsTarget = profile?.dailyCarbsTargetG;
    final fatTarget = profile?.dailyFatTargetG;

    return OrangeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Daily average, last 7 days',
              style: OrangeTypography.cardTitle,
            ),
          ),
          const SizedBox(height: 4),
          _MacroRow(
            label: 'Protein',
            subtitle: proteinTarget == null
                ? null
                : formatMacroTargetSubtitle(proteinTarget),
            value: '${formatCommaInt(summary.avgProteinG)} g',
          ),
          const Divider(height: 1, color: OrangeColors.divider),
          _MacroRow(
            label: 'Carbs',
            subtitle: carbsTarget == null
                ? null
                : formatMacroTargetSubtitle(carbsTarget),
            value: '${formatCommaInt(summary.avgCarbsG)} g',
          ),
          const Divider(height: 1, color: OrangeColors.divider),
          _MacroRow(
            label: 'Fat',
            subtitle: fatTarget == null
                ? null
                : formatMacroTargetSubtitle(fatTarget),
            value: '${formatCommaInt(summary.avgFatG)} g',
          ),
          const Divider(height: 1, color: OrangeColors.divider),
          _MacroRow(
            label: 'Fiber',
            subtitle: formatFiberSubtitle(summary),
            value: summary.avgFiberG == null
                ? null
                : '${formatCommaInt(summary.avgFiberG!)} g',
          ),
        ],
      ),
    );
  }
}

class _MacroRow extends StatelessWidget {
  final String label;
  final String? subtitle;
  final String? value;

  const _MacroRow({required this.label, this.subtitle, this.value});

  @override
  Widget build(BuildContext context) {
    final labelCol = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: OrangeTypography.rowTitle),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(subtitle!, style: OrangeTypography.rowSubtitle),
        ],
      ],
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: value == null
              ? labelCol
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final textScale = MediaQuery.textScalerOf(
                      context,
                    ).scale(1.0);
                    final valueText = Text(
                      value!,
                      style: OrangeTypography.rowValue,
                    );
                    if (textScale > 1.35 || constraints.maxWidth < 240) {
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
