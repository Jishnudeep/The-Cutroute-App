import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/widgets/confirm_destructive.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_bottom_nav.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_card.dart';
import '../features/nutrition/nutrition_logic.dart';
import '../features/nutrition/nutrition_models.dart';
import '../features/nutrition/nutrition_providers.dart';
import '../features/workouts/workout_orange_widgets.dart';

class NutritionTrackingScreen extends ConsumerStatefulWidget {
  const NutritionTrackingScreen({super.key});

  @override
  ConsumerState<NutritionTrackingScreen> createState() =>
      _NutritionTrackingScreenState();
}

class _NutritionTrackingScreenState
    extends ConsumerState<NutritionTrackingScreen>
    with WidgetsBindingObserver {
  Timer? _midnightTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnightTick();
    Future.microtask(() {
      if (!mounted) return;
      ref.read(nutritionDayControllerProvider.notifier).onTabEntered();
    });
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _scheduleMidnightTick();
      unawaited(
        ref.read(nutritionDayControllerProvider.notifier).syncClockIfNeeded(),
      );
      setState(() {});
    }
  }

  void _scheduleMidnightTick() {
    _midnightTimer?.cancel();
    final now = ref.read(nutritionClockProvider)();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    final delay =
        nextMidnight.difference(now) + const Duration(milliseconds: 50);
    if (delay.isNegative) return;
    _midnightTimer = Timer(delay, () {
      if (!mounted) return;
      _scheduleMidnightTick();
      unawaited(
        ref.read(nutritionDayControllerProvider.notifier).syncClockIfNeeded(),
      );
      setState(() {});
    });
  }

  DateTime _currentToday() => stripTime(ref.read(nutritionClockProvider)());

  Future<void> _pickDate(DateTime selectedDay, DateTime today) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDay.isAfter(today) ? today : selectedDay,
      firstDate: DateTime(2020, 1, 1),
      lastDate: today,
    );
    if (picked != null && mounted) {
      await ref
          .read(nutritionDayControllerProvider.notifier)
          .selectDate(picked);
    }
  }

  void _openAdd(DateTime selectedDay) {
    context.push(
      '/nutrition/meal',
      extra: MealFormArgs(mode: MealFormMode.add, date: selectedDay),
    );
  }

  void _openEdit(Meal meal, DateTime selectedDay) {
    context.push(
      '/nutrition/meal',
      extra: MealFormArgs(
        mode: MealFormMode.edit,
        date: selectedDay,
        meal: meal,
      ),
    );
  }

  void _openAddAgain(Meal meal) {
    final today = _currentToday();
    context.push(
      '/nutrition/meal',
      extra: MealFormArgs(mode: MealFormMode.repeat, date: today, meal: meal),
    );
  }

  Future<void> _confirmAndDelete(Meal meal) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete ${meal.name}?',
      message: 'This removes it from your log for this day.',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    await ref.read(nutritionDayControllerProvider.notifier).deleteMeal(meal);
  }

  Future<void> _showMealMenu(
    BuildContext buttonContext,
    Meal meal,
    DateTime selectedDay,
  ) async {
    final renderBox = buttonContext.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(buttonContext).context.findRenderObject() as RenderBox?;
    RelativeRect position = const RelativeRect.fromLTRB(100, 100, 0, 0);
    if (renderBox != null && overlay != null) {
      final topLeft = renderBox.localToGlobal(Offset.zero, ancestor: overlay);
      final bottomRight = renderBox.localToGlobal(
        renderBox.size.bottomRight(Offset.zero),
        ancestor: overlay,
      );
      position = RelativeRect.fromRect(
        Rect.fromPoints(topLeft, bottomRight),
        Offset.zero & overlay.size,
      );
    }

    final choice = await showMenu<String>(
      context: buttonContext,
      position: position,
      items: const [
        PopupMenuItem(value: 'edit', height: 48, child: Text('Edit')),
        PopupMenuItem(value: 'repeat', height: 48, child: Text('Add again')),
        PopupMenuItem(value: 'delete', height: 48, child: Text('Delete')),
      ],
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'edit':
        _openEdit(meal, selectedDay);
      case 'repeat':
        _openAddAgain(meal);
      case 'delete':
        await _confirmAndDelete(meal);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = _currentToday();
    final selectedDay = stripTime(ref.watch(selectedNutritionDateProvider));
    final dayState = ref.watch(nutritionDayControllerProvider);
    final isToday = !selectedDay.isBefore(today);

    return Scaffold(
      appBar: AppBar(
        scrolledUnderElevation: 0,
        title: Text('Nutrition', style: OrangeTypography.screenTitle),
      ),
      body: SafeArea(
        child: Column(
          children: [
            _DayNavigator(
              label: formatDayLabel(selectedDay, today),
              canGoNext: !isToday,
              onPrevious: () =>
                  ref.read(nutritionDayControllerProvider.notifier).stepDay(-1),
              onNext: isToday
                  ? null
                  : () => ref
                        .read(nutritionDayControllerProvider.notifier)
                        .stepDay(1),
              onPickDate: () => _pickDate(selectedDay, today),
            ),
            Expanded(
              child: RefreshIndicator(
                color: OrangeColors.accent,
                backgroundColor: OrangeColors.card,
                onRefresh: () =>
                    ref.read(nutritionDayControllerProvider.notifier).refresh(),
                child: _buildScrollableBody(dayState, selectedDay, isToday),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: KineticButton(
                text: 'Add meal',
                onPressed: () => _openAdd(selectedDay),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: const KineticBottomNav(currentIndex: 2),
    );
  }

  Widget _buildScrollableBody(
    NutritionDayState dayState,
    DateTime selectedDay,
    bool isToday,
  ) {
    if (dayState.isLoading && !dayState.hasData) {
      return const SingleChildScrollView(
        physics: AlwaysScrollableScrollPhysics(),
        child: SizedBox(
          height: 240,
          child: Center(
            child: CircularProgressIndicator(color: OrangeColors.accent),
          ),
        ),
      );
    }

    if (dayState.loadError != null && !dayState.hasData) {
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: ErrorBanner(
          userMessageFor(dayState.loadError!),
          onRetry: () => ref
              .read(nutritionDayControllerProvider.notifier)
              .loadDay(dayState.date),
        ),
      );
    }

    final summary = dayState.summary!;
    final meals = dayState.meals!;
    final groups = groupMealsForDisplay(meals);

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (dayState.actionError != null) ...[
            ErrorBanner(
              userMessageFor(dayState.actionError!),
              onRetry: dayState.canRetryActionError
                  ? () => ref
                        .read(nutritionDayControllerProvider.notifier)
                        .refresh()
                  : null,
            ),
            const SizedBox(height: 12),
          ],
          _TotalsSection(summary: summary),
          const SizedBox(height: 24),
          if (meals.isEmpty)
            KineticCard(
              padding: const EdgeInsets.all(20),
              child: Text(
                isToday
                    ? 'Nothing logged yet today. Add your first meal.'
                    : 'Nothing logged on this day.',
                style: OrangeTypography.body,
              ),
            )
          else
            for (final group in groups) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(group.heading, style: OrangeTypography.cardTitle),
              ),
              for (final meal in group.meals)
                _MealRowCard(
                  meal: meal,
                  onTap: () => _openEdit(meal, selectedDay),
                  onMenuTap: (btnCtx) =>
                      _showMealMenu(btnCtx, meal, selectedDay),
                ),
              const SizedBox(height: 14),
            ],
        ],
      ),
    );
  }
}

class _DayNavigator extends StatelessWidget {
  final String label;
  final bool canGoNext;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;
  final VoidCallback onPickDate;

  const _DayNavigator({
    required this.label,
    required this.canGoNext,
    required this.onPrevious,
    required this.onNext,
    required this.onPickDate,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(
              Icons.chevron_left,
              color: OrangeColors.textSecondary,
            ),
            tooltip: 'Previous day',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: onPrevious,
          ),
          Expanded(
            child: Semantics(
              button: true,
              label: 'Choose day: $label',
              excludeSemantics: true,
              onTap: onPickDate,
              child: InkWell(
                onTap: onPickDate,
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: OrangeTypography.cardTitle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.calendar_today_outlined,
                          size: 16,
                          color: OrangeColors.accent,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            color: OrangeColors.textSecondary,
            tooltip: 'Next day',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: canGoNext ? onNext : null,
          ),
        ],
      ),
    );
  }
}

class _TotalsSection extends StatelessWidget {
  final DailySummary summary;

  const _TotalsSection({required this.summary});

  @override
  Widget build(BuildContext context) {
    final targets = summary.targets;
    final consumed = summary.consumed;
    final budget = computeDailyCalorieBudget(summary);

    final String mainLine;
    final String? subLine;
    final String? cardioLine;
    if (budget != null) {
      if (budget.isOver) {
        mainLine = '${formatCommaInt(budget.diff)} kcal over';
      } else {
        mainLine = '${formatCommaInt(budget.diff)} kcal left';
      }
      subLine =
          '${formatCommaInt(budget.eaten)} of ${formatCommaInt(budget.budget)} kcal eaten';
      cardioLine = budget.cardioNote;
    } else {
      mainLine = '${formatCommaInt(consumed.calories)} kcal eaten';
      subLine = null;
      cardioLine = null;
    }

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final stackMacros = textScale > 1.35;

    final macroCards = [
      _MacroTile(
        label: 'Protein',
        eatenG: consumed.proteinG,
        targetG: targets?.dailyProteinTargetG,
      ),
      _MacroTile(
        label: 'Carbs',
        eatenG: consumed.carbsG,
        targetG: targets?.dailyCarbsTargetG,
      ),
      _MacroTile(
        label: 'Fat',
        eatenG: consumed.fatG,
        targetG: targets?.dailyFatTargetG,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: OrangeColors.accent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OrangeHeroNumber(
                  text: mainLine,
                  style: OrangeTypography.heroNumber,
                ),
                if (subLine != null) ...[
                  const SizedBox(height: 6),
                  Text(subLine, style: OrangeTypography.heroBody),
                ],
                if (cardioLine != null) ...[
                  const SizedBox(height: 4),
                  Text(cardioLine, style: OrangeTypography.heroStatLabel),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (stackMacros)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < macroCards.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                macroCards[i],
              ],
            ],
          )
        else
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < macroCards.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(child: macroCards[i]),
                ],
              ],
            ),
          ),
        if (formatFiberSummaryLine(consumed) case final fiberLine?) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              fiberLine,
              style: OrangeTypography.bodyMuted.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _MacroTile extends StatelessWidget {
  final String label;
  final double eatenG;
  final int? targetG;

  const _MacroTile({
    required this.label,
    required this.eatenG,
    required this.targetG,
  });

  @override
  Widget build(BuildContext context) {
    return KineticCard(
      padding: const EdgeInsets.all(14),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: OrangeTypography.cardSubtitle),
            const SizedBox(height: 4),
            Text(
              '${formatMacroGrams(eatenG)} g',
              style: OrangeTypography.rowValue.copyWith(fontSize: 18),
            ),
            if (targetG != null) ...[
              const SizedBox(height: 2),
              Text(
                'of ${formatCommaInt(targetG!)} g',
                style: OrangeTypography.cardSubtitle,
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: macroProgressShare(eatenG, targetG!),
                minHeight: 5,
                borderRadius: BorderRadius.circular(3),
                backgroundColor: OrangeColors.raised,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  OrangeColors.accent,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MealRowCard extends StatelessWidget {
  final Meal meal;
  final VoidCallback onTap;
  final void Function(BuildContext buttonContext) onMenuTap;

  const _MealRowCard({
    required this.meal,
    required this.onTap,
    required this.onMenuTap,
  });

  @override
  Widget build(BuildContext context) {
    final macros = formatMealMacrosSubtitle(meal);
    final isEstimate = meal.source?.isEstimate == true;

    return KineticCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
      isInteractive: true,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(meal.name, style: OrangeTypography.rowTitle),
                    if (isEstimate)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: OrangeColors.raised,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Estimate',
                          style: OrangeTypography.badge.copyWith(fontSize: 12),
                        ),
                      ),
                  ],
                ),
                if (macros.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(macros, style: OrangeTypography.rowSubtitle),
                ],
                const SizedBox(height: 4),
                Text(
                  '${formatCommaInt(meal.calories)} kcal',
                  style: OrangeTypography.rowValue,
                ),
              ],
            ),
          ),
          Builder(
            builder: (buttonContext) => IconButton(
              icon: const Icon(
                Icons.more_vert,
                color: OrangeColors.textSecondary,
              ),
              tooltip: 'Meal actions for ${meal.name}',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: () => onMenuTap(buttonContext),
            ),
          ),
        ],
      ),
    );
  }
}
