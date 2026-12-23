import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_bottom_nav.dart';
import '../features/nutrition/nutrition_models.dart';
import '../features/profile/profile_models.dart';
import '../features/profile/profile_repository.dart';
import '../features/today/today_logic.dart';
import '../features/today/today_providers.dart';
import '../features/workouts/workout_orange_widgets.dart';

class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen>
    with WidgetsBindingObserver {
  Timer? _midnightTimer;
  bool _openingProfile = false;
  bool _openingTargets = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnightTick();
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
      ref.read(selectedTodayDateProvider.notifier).syncWithClock();
    }
  }

  void _scheduleMidnightTick() {
    _midnightTimer?.cancel();
    final now = ref.read(todayClockProvider)();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    final delay =
        nextMidnight.difference(now) + const Duration(milliseconds: 50);
    if (delay.isNegative) return;
    _midnightTimer = Timer(delay, () {
      if (!mounted) return;
      _scheduleMidnightTick();
      ref.read(selectedTodayDateProvider.notifier).syncWithClock();
    });
  }

  void _reloadAll() {
    ref.invalidate(todayWeekStripProvider);
    ref.invalidate(todaySummaryProvider);
    ref.invalidate(profileProvider);
  }

  Future<void> _onRefresh() async {
    _reloadAll();
    await Future.wait([
      ref
          .read(todayWeekStripProvider.future)
          .catchError((_) => <DailyMealTotal>[]),
      ref
          .read(todaySummaryProvider.future)
          .catchError(
            (_) => const DailySummary(
              date: '',
              targets: null,
              consumed: MealConsumed(
                calories: 0,
                proteinG: 0,
                carbsG: 0,
                fatG: 0,
                fiberG: 0,
              ),
            ),
          ),
    ]);
  }

  Future<void> _openProfile() async {
    if (_openingProfile) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    _openingProfile = true;
    try {
      await router.push('/profile');
      if (!mounted) return;
      _reloadAll();
    } finally {
      _openingProfile = false;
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
      _reloadAll();
    } finally {
      _openingTargets = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateState = ref.watch(selectedTodayDateProvider);
    final weekStripAsync = ref.watch(todayWeekStripProvider);
    final summaryAsync = ref.watch(todaySummaryProvider);
    final profileAsync = ref.watch(profileProvider);

    final today = dateState.today;
    final selectedDay = dateState.selectedDay;
    final title = formatTodayHeaderTitle(selectedDay, today);
    final canPrev = canGoPreviousDay(selectedDay, today);
    final canNext = canGoNextDay(selectedDay, today);

    return OrangeThemeScope(
      child: Scaffold(
        backgroundColor: OrangeColors.background,
        body: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            color: OrangeColors.accent,
            backgroundColor: OrangeColors.card,
            onRefresh: _onRefresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                const SizedBox(height: 12),
                _TodayHeader(
                  title: title,
                  canGoPrevious: canPrev,
                  canGoNext: canNext,
                  profile: profileAsync.value,
                  onPrevious: () =>
                      ref.read(selectedTodayDateProvider.notifier).step(-1),
                  onNext: () =>
                      ref.read(selectedTodayDateProvider.notifier).step(1),
                  onProfileTap: _openProfile,
                ),
                const SizedBox(height: 6),
                weekStripAsync.when(
                  loading: () => const _WeekStripSkeleton(),
                  error: (err, _) => Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    child: ErrorBanner(
                      userMessageFor(err),
                      onRetry: () => ref.invalidate(todayWeekStripProvider),
                    ),
                  ),
                  data: (totals) => _WeekStrip(
                    days: buildTodayWeekStrip(
                      today: today,
                      selectedDay: selectedDay,
                      dailyTotals: totals,
                    ),
                    onSelect: (day) => ref
                        .read(selectedTodayDateProvider.notifier)
                        .select(day),
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: summaryAsync.when(
                    loading: () => const OrangeSkeletonCard(
                      key: Key('today-status-skeleton'),
                      height: 152,
                    ),
                    error: (err, _) => ErrorBanner(
                      userMessageFor(err),
                      onRetry: () => ref.invalidate(todaySummaryProvider),
                    ),
                    data: (summary) {
                      final cardData = buildTodayStatusCardData(summary);
                      if (cardData == null) {
                        return _NoTargetsCard(onSetTargets: _openDailyTargets);
                      }
                      return _StatusCard(data: cardData);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: const KineticBottomNav(
          currentIndex: 0,
          orangeStyle: true,
        ),
      ),
    );
  }
}

class _TodayHeader extends StatelessWidget {
  final String title;
  final bool canGoPrevious;
  final bool canGoNext;
  final Profile? profile;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onProfileTap;

  const _TodayHeader({
    required this.title,
    required this.canGoPrevious,
    required this.canGoNext,
    required this.profile,
    required this.onPrevious,
    required this.onNext,
    required this.onProfileTap,
  });

  @override
  Widget build(BuildContext context) {
    final initial = profileAvatarInitial(profile);

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 12, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Previous day',
                  onPressed: canGoPrevious ? onPrevious : null,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: Icon(
                    Icons.chevron_left,
                    color: canGoPrevious
                        ? OrangeColors.textSecondary
                        : OrangeColors.textSecondary.withValues(alpha: 0.4),
                  ),
                ),
                Flexible(
                  child: Semantics(
                    header: true,
                    child: OrangeWordFitHeadline(
                      text: title,
                      style: OrangeTypography.screenTitle,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Next day',
                  onPressed: canGoNext ? onNext : null,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: Icon(
                    Icons.chevron_right,
                    color: canGoNext
                        ? OrangeColors.textSecondary
                        : OrangeColors.textSecondary.withValues(alpha: 0.4),
                  ),
                ),
              ],
            ),
          ),
          Semantics(
            button: true,
            label: 'Profile',
            excludeSemantics: true,
            child: Tooltip(
              message: 'Profile',
              child: InkWell(
                onTap: onProfileTap,
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: OrangeColors.card,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: OrangeColors.outline,
                          width: 1,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: initial != null
                          ? Text(
                              initial,
                              style: OrangeTypography.cardTitle.copyWith(
                                fontFamily:
                                    OrangeTypography.screenTitle.fontFamily,
                                fontWeight: FontWeight.w700,
                                color: OrangeColors.text,
                              ),
                            )
                          : const Icon(
                              Icons.person_outline,
                              size: 20,
                              color: OrangeColors.textSecondary,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekStripSkeleton extends StatelessWidget {
  const _WeekStripSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: const Key('today-strip-skeleton'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: SizedBox(
                height: 52,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: OrangeColors.raised,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: 26,
                      height: 26,
                      decoration: const BoxDecoration(
                        color: OrangeColors.raised,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WeekStrip extends StatelessWidget {
  final List<TodayWeekStripDay> days;
  final ValueChanged<DateTime> onSelect;

  const _WeekStrip({required this.days, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: const Key('today-week-strip'),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          for (final day in days)
            Expanded(
              child: Semantics(
                button: true,
                selected: day.isSelected,
                label: day.semanticsLabel,
                excludeSemantics: true,
                child: InkWell(
                  onTap: () => onSelect(day.date),
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            day.weekdayLetter,
                            style: OrangeTypography.chartAxis.copyWith(
                              color: day.isSelected
                                  ? OrangeColors.text
                                  : OrangeColors.textSecondary,
                              fontWeight: day.isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: day.hasFoodLogged
                                  ? OrangeColors.raised
                                  : Colors.transparent,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: day.isSelected
                                    ? OrangeColors.accent
                                    : (day.hasFoodLogged
                                          ? OrangeColors.raised
                                          : OrangeColors.outline),
                                width: day.isSelected ? 2 : 1.5,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: day.hasFoodLogged
                                ? const Icon(
                                    Icons.check,
                                    size: 14,
                                    color: OrangeColors.text,
                                  )
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NoTargetsCard extends StatelessWidget {
  final VoidCallback onSetTargets;

  const _NoTargetsCard({required this.onSetTargets});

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
          Text(
            'Daily targets',
            style: OrangeTypography.heroStat.copyWith(
              color: OrangeColors.onAccent,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Add your calorie and macro targets to see what is left today.',
            style: OrangeTypography.heroBody,
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: onSetTargets,
            style: FilledButton.styleFrom(
              backgroundColor: OrangeColors.onAccent,
              foregroundColor: OrangeColors.accent,
              minimumSize: const Size(48, 48),
              shape: const StadiumBorder(),
            ),
            child: const Text('Set your daily targets'),
          ),
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  final TodayStatusCardData data;

  const _StatusCard({required this.data});

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: OrangeColors.accent,
        borderRadius: BorderRadius.circular(16),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final shouldStack = textScale >= 1.6 || constraints.maxWidth < 260;

          final kcalBlock = _HeroFigureBlock(figure: data.calories);
          final proteinBlock = _HeroFigureBlock(figure: data.protein);
          final carbsBlock = _MinorMacroBlock(macro: data.carbs);
          final fatBlock = _MinorMacroBlock(macro: data.fat);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (shouldStack) ...[
                kcalBlock,
                const SizedBox(height: 16),
                proteinBlock,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: kcalBlock),
                    const SizedBox(width: 20),
                    Expanded(child: proteinBlock),
                  ],
                ),
              const SizedBox(height: 14),
              if (shouldStack) ...[
                carbsBlock,
                const SizedBox(height: 12),
                fatBlock,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: carbsBlock),
                    const SizedBox(width: 20),
                    Expanded(child: fatBlock),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

class _HeroFigureBlock extends StatelessWidget {
  final TodayFigure figure;

  const _HeroFigureBlock({required this.figure});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: figure.semanticsLabel,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          OrangeHeroNumber(text: figure.primary),
          const SizedBox(height: 4),
          Text(figure.secondary, style: OrangeTypography.heroStatLabel),
          if (figure.share != null) ...[
            const SizedBox(height: 9),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: figure.share,
                minHeight: 6,
                backgroundColor: OrangeColors.dividerOnAccent,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  OrangeColors.onAccent,
                ),
              ),
            ),
          ],
          if (figure.note != null) ...[
            const SizedBox(height: 6),
            Text(
              figure.note!,
              style: OrangeTypography.heroStatLabel.copyWith(fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class _MinorMacroBlock extends StatelessWidget {
  final TodayMinorMacro macro;

  const _MinorMacroBlock({required this.macro});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: macro.semanticsLabel,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            macro.label,
            style: OrangeTypography.heroStatLabel.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (macro.share != null) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: macro.share,
                minHeight: 4,
                backgroundColor: OrangeColors.dividerOnAccent,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  OrangeColors.onAccent,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
