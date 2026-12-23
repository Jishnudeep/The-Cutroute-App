import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_bottom_nav.dart';
import '../core/widgets/profile_initial_avatar.dart';
import '../features/cardio/cardio_logic.dart';
import '../features/cardio/cardio_models.dart';
import '../features/nutrition/nutrition_models.dart';
import '../features/nutrition/nutrition_providers.dart';
import '../features/profile/profile_models.dart';
import '../features/profile/profile_repository.dart';
import '../features/recovery/recovery_providers.dart';
import '../features/routines/routine_editor_controller.dart';
import '../features/routines/routine_list_controller.dart';
import '../features/routines/routine_models.dart';
import '../features/today/today_logic.dart';
import '../features/today/today_providers.dart';
import '../features/weight/weight_models.dart';
import '../features/weight/weight_providers.dart';
import '../features/workouts/active_workout_controller.dart';
import '../features/workouts/workout_detail_providers.dart';
import '../features/workouts/workout_models.dart';
import '../features/workouts/workout_orange_widgets.dart';
import '../features/workouts/workout_progress_providers.dart';
import '../features/workouts/workout_start_flow.dart';
import 'log_weight_sheet.dart';
import 'steps_sheet.dart';
import 'workouts_routines_screen.dart'
    show activeWorkoutSessionProvider, workoutCalendarProvider;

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
  bool _openingMeal = false;
  bool _openingReviews = false;
  bool _openingWorkoutDetail = false;
  bool _openingRoutineEditor = false;
  bool _openingWeightSheet = false;
  bool _openingStepsSheet = false;
  bool _openingCardioForm = false;
  bool _openingLogSheet = false;
  bool _isStartingWorkout = false;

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
      if (ref.read(selectedTodayDateProvider.notifier).syncWithClock()) {
        _reloadClockDependentSources();
      }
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
      if (ref.read(selectedTodayDateProvider.notifier).syncWithClock()) {
        _reloadClockDependentSources();
      }
    });
  }

  void _reloadClockDependentSources() {
    ref.invalidate(weightTrendProvider);
    ref.invalidate(latestWeightLogProvider);
    ref.invalidate(weightHistoryProvider);
    ref.invalidate(activeWorkoutSessionProvider);
    ref.invalidate(muscleRecoveryProvider);
    ref.invalidate(recoveryHistoryProvider);
    ref.invalidate(profileProvider);
  }

  void _reloadMeals() {
    ref.invalidate(todayWeekStripProvider);
    ref.invalidate(todaySummaryProvider);
    ref.invalidate(todayMealsProvider);
    ref.invalidate(todayRecentMealsProvider);
    ref.invalidate(dailyMealsProvider);
  }

  void _reloadWeights() {
    ref.invalidate(weightHistoryProvider);
    ref.invalidate(weightTrendProvider);
    ref.invalidate(latestWeightLogProvider);
  }

  void _reloadWorkouts() {
    ref.invalidate(activeWorkoutSessionProvider);
    ref.invalidate(muscleRecoveryProvider);
    ref.invalidate(recoveryHistoryProvider);
    ref.invalidate(workoutCalendarProvider);
    ref.invalidate(routineListControllerProvider);
    ref.invalidate(workoutDetailProvider);
  }

  void _reloadAll() {
    _reloadMeals();
    _reloadWeights();
    _reloadWorkouts();
    ref.invalidate(todayCardioSessionsProvider);
    ref.invalidate(todayStepsProvider);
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
      ref.read(todayMealsProvider.future).catchError((_) => <Meal>[]),
      ref.read(todayRecentMealsProvider.future).catchError((_) => <Meal>[]),
      ref
          .read(weightHistoryProvider.future)
          .catchError((_) => <WeightLogEntry>[]),
      ref
          .read(recoveryHistoryProvider.future)
          .catchError((_) => <WorkoutSession>[]),
      ref
          .read(todayCardioSessionsProvider.future)
          .catchError((_) => <CardioSession>[]),
      ref.read(todayStepsProvider.future).catchError((_) => <StepDay>[]),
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
      ref.invalidate(profileProvider);
      ref.invalidate(todaySummaryProvider);
    } finally {
      _openingTargets = false;
    }
  }

  Future<void> _openMealForm(MealFormArgs args) async {
    if (_openingMeal) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    _openingMeal = true;
    try {
      await router.push('/nutrition/meal', extra: args);
      if (!mounted) return;
      _reloadMeals();
    } finally {
      _openingMeal = false;
    }
  }

  Future<void> _openReviews() async {
    if (_openingReviews) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    _openingReviews = true;
    try {
      await router.push('/ai-reviews');
    } finally {
      _openingReviews = false;
    }
  }

  Future<void> _openPastWorkout(String workoutId) async {
    if (_openingWorkoutDetail) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    _openingWorkoutDetail = true;
    try {
      await router.push('/workout/$workoutId');
      if (!mounted) return;
      _reloadWorkouts();
    } finally {
      _openingWorkoutDetail = false;
    }
  }

  Future<void> _openBuildRoutine() async {
    if (_openingRoutineEditor) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    _openingRoutineEditor = true;
    try {
      ref.read(routineEditorControllerProvider.notifier).startNew();
      await router.push('/routine/new');
      if (!mounted) return;
      ref.read(routineListControllerProvider.notifier).refresh();
    } finally {
      _openingRoutineEditor = false;
    }
  }

  Future<void> _pushActiveWorkout() async {
    await pushActiveWorkoutRoute(
      context,
      onReturned: () {
        _reloadWorkouts();
      },
    );
  }

  Future<void> _resumeWorkout(WorkoutSession session) async {
    if (_isStartingWorkout) return;
    setState(() => _isStartingWorkout = true);
    try {
      var routinesState = ref.read(routineListControllerProvider);
      if (routinesState.hasError) {
        await ref.read(routineListControllerProvider.notifier).refresh();
        if (!mounted) return;
        routinesState = ref.read(routineListControllerProvider);
      } else if (!routinesState.hasValue) {
        try {
          await ref.read(routineListControllerProvider.future);
        } catch (_) {
          // Error is inspected on the provider state below.
        }
        if (!mounted) return;
        routinesState = ref.read(routineListControllerProvider);
      }

      if (routinesState.hasError) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(userMessageFor(routinesState.error!))),
        );
        return;
      }

      final routines = routinesState.asData?.value;
      if (routines == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Couldn't load your routines. Please try again."),
          ),
        );
        return;
      }

      Routine? matching;
      if (session.routineId != null) {
        for (final r in routines) {
          if (r.id == session.routineId) {
            matching = r;
            break;
          }
        }
      }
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

      unawaited(
        ref
            .read(activeWorkoutControllerProvider.notifier)
            .resume(matching, session),
      );
      await _pushActiveWorkout();
    } finally {
      if (mounted) setState(() => _isStartingWorkout = false);
    }
  }

  Future<void> _startRoutine(Routine routine) async {
    if (_isStartingWorkout) return;
    setState(() => _isStartingWorkout = true);
    Future<void>? navFuture;
    try {
      await startRoutineWithConflictCheck(
        ref: ref,
        routine: routine,
        onReadyToNavigate: () {
          navFuture = _pushActiveWorkout();
        },
        onConflict: (existing) {
          if (!mounted) return;
          showUnfinishedWorkoutDialog(
            context,
            ref,
            routine,
            existing,
            orangeTheme: true,
            onPushActiveWorkout: () {
              unawaited(_pushActiveWorkout());
            },
            onDiscardedAndStarted: () {
              if (!mounted) return;
              _reloadWorkouts();
            },
          );
        },
      );
      if (navFuture != null) {
        await navFuture;
      }
    } finally {
      if (mounted) setState(() => _isStartingWorkout = false);
    }
  }

  Future<void> _openWeightSheet(DateTime? day) async {
    if (_openingWeightSheet) return;
    _openingWeightSheet = true;
    try {
      await showLogWeightSheet(context, date: day);
      if (!mounted) return;
      _reloadWeights();
    } finally {
      _openingWeightSheet = false;
    }
  }

  Future<void> _openStepsSheet({
    required DateTime day,
    required DateTime today,
    required int? currentSteps,
    bool fetchInitialIfMissing = false,
  }) async {
    if (_openingStepsSheet) return;
    _openingStepsSheet = true;
    try {
      final saved = await showStepsSheet(
        context,
        day: day,
        today: today,
        initialSteps: currentSteps,
        orangeTheme: true,
        fetchInitialIfMissing: fetchInitialIfMissing,
      );
      if (saved && mounted) {
        ref.invalidate(todayStepsProvider);
      }
    } finally {
      _openingStepsSheet = false;
    }
  }

  Future<void> _openCardioForm(DateTime day) async {
    if (_openingCardioForm) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    _openingCardioForm = true;
    try {
      await router.push('/cardio/session', extra: day);
      if (!mounted) return;
      ref.invalidate(todayCardioSessionsProvider);
      ref.invalidate(todaySummaryProvider);
      ref.invalidate(progressCardioHistoryProvider);
    } finally {
      _openingCardioForm = false;
    }
  }

  Future<void> _openLogSheet() async {
    if (_openingLogSheet) return;
    _openingLogSheet = true;
    try {
      final action = await showOrangeModalBottomSheet<_LogSheetAction>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => const _TodayLogSheet(),
      );
      if (!mounted || action == null) return;
      final dateState = ref.read(selectedTodayDateProvider);
      final today = dateState.today;
      final selectedDay = dateState.selectedDay;
      final isToday = selectedDay == today;
      switch (action.kind) {
        case _LogSheetActionKind.meal:
          await _openMealForm(
            MealFormArgs(mode: MealFormMode.add, date: selectedDay),
          );
        case _LogSheetActionKind.weight:
          await _openWeightSheet(isToday ? null : selectedDay);
        case _LogSheetActionKind.workout:
          if (action.openWorkouts) {
            final router = GoRouter.maybeOf(context);
            if (router != null) {
              router.go('/workouts');
            }
            return;
          }
          final workout = action.workout;
          if (workout == null) return;
          switch (workout.kind) {
            case TodayWorkoutNextKind.resume:
              if (workout.activeSession != null) {
                await _resumeWorkout(workout.activeSession!);
              }
            case TodayWorkoutNextKind.start:
              if (workout.routine != null) {
                await _startRoutine(workout.routine!);
              }
            case TodayWorkoutNextKind.buildRoutine:
              await _openBuildRoutine();
          }
        case _LogSheetActionKind.cardio:
          await _openCardioForm(selectedDay);
        case _LogSheetActionKind.steps:
          final stepsAsync = ref.read(todayStepsProvider);
          final loadedSteps = stepsAsync.asData?.value;
          final currentSteps = loadedSteps != null
              ? stepsForDay(loadedSteps, stripTime(selectedDay))
              : null;
          await _openStepsSheet(
            day: selectedDay,
            today: today,
            currentSteps: currentSteps,
            fetchInitialIfMissing: !isToday && loadedSteps == null,
          );
      }
    } finally {
      _openingLogSheet = false;
    }
  }

  void _openCardioTab() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go('/cardio');
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(todayClockProvider)();
    final dateState = ref.watch(selectedTodayDateProvider);
    final weekStripAsync = ref.watch(todayWeekStripProvider);
    final summaryAsync = ref.watch(todaySummaryProvider);
    final mealsAsync = ref.watch(todayMealsProvider);
    final recentsAsync = ref.watch(todayRecentMealsProvider);
    final weightHistoryAsync = ref.watch(weightHistoryProvider);
    final weightTrendAsync = ref.watch(weightTrendProvider);
    final latestWeightAsync = ref.watch(latestWeightLogProvider);
    final routinesAsync = ref.watch(routineListControllerProvider);
    final activeSessionAsync = ref.watch(activeWorkoutSessionProvider);
    final workoutsHistoryAsync = ref.watch(recoveryHistoryProvider);
    final recoveryAsync = ref.watch(muscleRecoveryProvider);
    final cardioAsync = ref.watch(todayCardioSessionsProvider);
    final stepsAsync = ref.watch(todayStepsProvider);
    final profileAsync = ref.watch(profileProvider);

    final today = dateState.today;
    final selectedDay = dateState.selectedDay;
    final isToday = selectedDay == today;
    final wireSelectedDay = formatWireDate(selectedDay);
    final title = formatTodayHeaderTitle(selectedDay, today);
    final canPrev = canGoPreviousDay(selectedDay, today);
    final canNext = canGoNextDay(selectedDay, today);

    // Watch detail for each completed workout on the selected day so sets and
    // effort populate once loaded; failures silently omit sets/effort.
    final workoutDetails = <String, WorkoutDetail>{};
    final historyValue = workoutsHistoryAsync.asData?.value;
    if (historyValue != null) {
      for (final s in historyValue) {
        if (s.status == 'completed' && s.localDate == wireSelectedDay) {
          final detailAsync = ref.watch(workoutDetailProvider(s.id));
          final detail = detailAsync.asData?.value;
          if (detail != null) {
            workoutDetails[s.id] = detail;
          }
        }
      }
    }

    final loggedItems = buildTodayLoggedItems(
      selectedDay: selectedDay,
      today: today,
      weightHistory: weightHistoryAsync.asData?.value,
      weightTrend: weightTrendAsync.asData?.value,
      meals: mealsAsync.asData?.value,
      workouts: historyValue,
      workoutDetails: workoutDetails,
      cardioSessions: cardioAsync.asData?.value,
    );

    final logErrors = <_SourceError>[
      if (mealsAsync.hasError)
        _SourceError(
          message: userMessageFor(mealsAsync.error!),
          onRetry: () => ref.invalidate(todayMealsProvider),
        ),
      if (weightHistoryAsync.hasError && !isToday)
        _SourceError(
          message: userMessageFor(weightHistoryAsync.error!),
          onRetry: () => ref.invalidate(weightHistoryProvider),
        ),
      if (workoutsHistoryAsync.hasError && !isToday)
        _SourceError(
          message: userMessageFor(workoutsHistoryAsync.error!),
          onRetry: () => ref.invalidate(recoveryHistoryProvider),
        ),
      if (cardioAsync.hasError)
        _SourceError(
          message: userMessageFor(cardioAsync.error!),
          onRetry: () => ref.invalidate(todayCardioSessionsProvider),
        ),
    ];

    final anyLogLoading =
        mealsAsync.isLoading ||
        weightHistoryAsync.isLoading ||
        workoutsHistoryAsync.isLoading ||
        cardioAsync.isLoading;

    final showLoggedSection = isToday
        ? (loggedItems.isNotEmpty || logErrors.isNotEmpty)
        : true;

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
              padding: const EdgeInsets.only(bottom: 96),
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
                      final cardData = buildTodayStatusCardData(
                        summary,
                        isPastDay: !isToday,
                      );
                      if (cardData == null) {
                        return _NoTargetsCard(onSetTargets: _openDailyTargets);
                      }
                      return _StatusCard(data: cardData);
                    },
                  ),
                ),
                if (isToday)
                  _NextSection(
                    now: now,
                    today: today,
                    summaryAsync: summaryAsync,
                    mealsAsync: mealsAsync,
                    recentsAsync: recentsAsync,
                    weightHistoryAsync: weightHistoryAsync,
                    latestWeightAsync: latestWeightAsync,
                    routinesAsync: routinesAsync,
                    activeSessionAsync: activeSessionAsync,
                    workoutsHistoryAsync: workoutsHistoryAsync,
                    recoveryAsync: recoveryAsync,
                    stepsAsync: stepsAsync,
                    stepGoal: profileAsync.asData?.value.stepGoal,
                    isStartingWorkout: _isStartingWorkout,
                    onResumeWorkout: _resumeWorkout,
                    onStartRoutine: _startRoutine,
                    onBuildRoutine: _openBuildRoutine,
                    onLogWeight: () => _openWeightSheet(null),
                    onAddMeal: (mealType) => _openMealForm(
                      MealFormArgs(
                        mode: MealFormMode.add,
                        date: today,
                        presetMealType: mealType,
                      ),
                    ),
                    onRepeatMeal: (meal, mealType) => _openMealForm(
                      MealFormArgs(
                        mode: MealFormMode.repeat,
                        date: today,
                        meal: meal,
                        presetMealType: mealType,
                      ),
                    ),
                    onAddSteps: (steps) => _openStepsSheet(
                      day: today,
                      today: today,
                      currentSteps: steps,
                    ),
                    onOpenReviews: _openReviews,
                    onRetryWeight: () => ref.invalidate(weightHistoryProvider),
                    onRetryRoutines: () => ref
                        .read(routineListControllerProvider.notifier)
                        .refresh(),
                    onRetryActive: () =>
                        ref.invalidate(activeWorkoutSessionProvider),
                    onRetryWorkoutHistory: () =>
                        ref.invalidate(recoveryHistoryProvider),
                    onRetryRecents: () =>
                        ref.invalidate(todayRecentMealsProvider),
                    onRetrySteps: () => ref.invalidate(todayStepsProvider),
                  ),
                if (showLoggedSection) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
                    child: Semantics(
                      header: true,
                      child: Text(
                        isToday ? 'Logged today' : 'Logged',
                        style: OrangeTypography.cardSubtitle.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  for (final err in logErrors)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: ErrorBanner(err.message, onRetry: err.onRetry),
                    ),
                  if (loggedItems.isEmpty &&
                      !isToday &&
                      logErrors.isEmpty &&
                      !anyLogLoading)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 8,
                      ),
                      child: Text(
                        'Nothing logged on this day.',
                        style: OrangeTypography.bodyMuted,
                      ),
                    )
                  else
                    // Reserve room for the 56 dp + button (16 dp margin) plus an 8 dp gap.
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 80, 0),
                      child: Builder(
                        builder: (rowContext) {
                          final timeStyle = DefaultTextStyle.of(rowContext)
                              .style
                              .merge(
                                OrangeTypography.rowSubtitle.copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              );
                          final timeColumnWidth = _measureLoggedTimeColumnWidth(
                            rowContext,
                            timeStyle,
                            itemTimes: [
                              for (final item in loggedItems)
                                if (item.time != null) item.time!,
                            ],
                          );
                          return Column(
                            children: [
                              for (final item in loggedItems)
                                _LoggedRow(
                                  item: item,
                                  timeColumnWidth: timeColumnWidth,
                                  onTap: () {
                                    switch (item.kind) {
                                      case TodayLoggedItemKind.weighIn:
                                        _openWeightSheet(
                                          isToday ? null : selectedDay,
                                        );
                                      case TodayLoggedItemKind.meal:
                                        if (item.meal != null) {
                                          _openMealForm(
                                            MealFormArgs(
                                              mode: MealFormMode.edit,
                                              date: selectedDay,
                                              meal: item.meal,
                                            ),
                                          );
                                        }
                                      case TodayLoggedItemKind.workout:
                                        if (item.workout != null) {
                                          _openPastWorkout(item.workout!.id);
                                        }
                                      case TodayLoggedItemKind.cardio:
                                        _openCardioTab();
                                    }
                                  },
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        floatingActionButton: Semantics(
          key: const Key('today-log-fab'),
          button: true,
          label: 'Log',
          excludeSemantics: true,
          onTap: _openLogSheet,
          child: SizedBox(
            width: 56,
            height: 56,
            child: Tooltip(
              message: 'Log',
              child: Material(
                color: OrangeColors.text,
                elevation: 4,
                shadowColor: Colors.black.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: _openLogSheet,
                  child: const Center(
                    child: Icon(
                      Icons.add,
                      size: 28,
                      color: OrangeColors.onAccent,
                    ),
                  ),
                ),
              ),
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

class _SourceError {
  final String message;
  final VoidCallback onRetry;

  const _SourceError({required this.message, required this.onRetry});
}

enum _LogSheetActionKind { meal, weight, workout, cardio, steps }

class _LogSheetAction {
  final _LogSheetActionKind kind;
  final TodayWorkoutNextData? workout;
  final bool openWorkouts;

  const _LogSheetAction(this.kind, {this.workout, this.openWorkouts = false});
}

class _TodayLogSheet extends ConsumerStatefulWidget {
  const _TodayLogSheet();

  @override
  ConsumerState<_TodayLogSheet> createState() => _TodayLogSheetState();
}

class _TodayLogSheetState extends ConsumerState<_TodayLogSheet> {
  bool _picked = false;

  void _pick(_LogSheetAction action) {
    if (_picked) return;
    _picked = true;
    Navigator.of(context).pop(action);
  }

  @override
  Widget build(BuildContext context) {
    final dateState = ref.watch(selectedTodayDateProvider);
    final today = dateState.today;
    final selectedDay = dateState.selectedDay;
    final isToday = selectedDay == today;

    final weightHistoryAsync = ref.watch(weightHistoryProvider);
    final latestWeightAsync = ref.watch(latestWeightLogProvider);
    final routinesAsync = ref.watch(routineListControllerProvider);
    final activeSessionAsync = ref.watch(activeWorkoutSessionProvider);
    final workoutsHistoryAsync = ref.watch(recoveryHistoryProvider);
    final stepsAsync = ref.watch(todayStepsProvider);

    final weightSubtitle = formatLogSheetWeightSubtitle(
      today: today,
      isLoading:
          !weightHistoryAsync.hasValue &&
          !latestWeightAsync.hasValue &&
          (weightHistoryAsync.isLoading || latestWeightAsync.isLoading),
      hasError:
          (weightHistoryAsync.hasError || latestWeightAsync.hasError) &&
          !weightHistoryAsync.hasValue &&
          !latestWeightAsync.hasValue,
      history: weightHistoryAsync.asData?.value,
      latest: latestWeightAsync.asData?.value,
    );

    final stepsSubtitle = formatLogSheetStepsSubtitle(
      isToday: isToday,
      selectedDay: selectedDay,
      isLoading: stepsAsync.isLoading && !stepsAsync.hasValue,
      hasError: stepsAsync.hasError && !stepsAsync.hasValue,
      steps: stepsAsync.asData?.value,
    );

    TodayLogSheetWorkoutState? workoutState;
    if (isToday) {
      workoutState = buildLogSheetWorkoutState(
        routines: routinesAsync.hasError ? null : routinesAsync.asData?.value,
        history: workoutsHistoryAsync.hasError
            ? null
            : workoutsHistoryAsync.asData?.value,
        activeSession: activeSessionAsync.hasError
            ? null
            : activeSessionAsync.asData?.value,
        isActiveLoading:
            activeSessionAsync.isLoading && !activeSessionAsync.hasValue,
        hasActiveError: activeSessionAsync.hasError,
        hasRoutinesError: routinesAsync.hasError,
        hasHistoryError: workoutsHistoryAsync.hasError,
      );
    }

    final title = formatLogSheetTitle(selectedDay, today);

    return SafeArea(
      key: const Key('today-log-sheet'),
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 32,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: OrangeColors.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: OrangeTypography.screenTitle.copyWith(fontSize: 20),
                ),
              ),
              const SizedBox(height: 6),
              _LogSheetRow(
                rowKey: const Key('log-sheet-row-meal'),
                icon: Icons.restaurant,
                title: 'Meal',
                subtitle: 'Type it, take a photo, or repeat a recent one',
                onTap: () =>
                    _pick(const _LogSheetAction(_LogSheetActionKind.meal)),
              ),
              _LogSheetRow(
                rowKey: const Key('log-sheet-row-weight'),
                icon: Icons.monitor_weight_outlined,
                title: 'Weight',
                subtitle: weightSubtitle,
                onTap: () =>
                    _pick(const _LogSheetAction(_LogSheetActionKind.weight)),
              ),
              if (isToday && workoutState != null)
                _LogSheetRow(
                  rowKey: const Key('log-sheet-row-workout'),
                  icon: Icons.fitness_center,
                  title: 'Workout',
                  subtitle: workoutState.subtitle,
                  onTap: () => _pick(
                    _LogSheetAction(
                      _LogSheetActionKind.workout,
                      workout: workoutState!.actionData,
                      openWorkouts: workoutState.openWorkoutsTab,
                    ),
                  ),
                ),
              _LogSheetRow(
                rowKey: const Key('log-sheet-row-cardio'),
                icon: Icons.directions_run,
                title: 'Cardio',
                subtitle: 'Walk, run, cycle, swim',
                onTap: () =>
                    _pick(const _LogSheetAction(_LogSheetActionKind.cardio)),
              ),
              _LogSheetRow(
                rowKey: const Key('log-sheet-row-steps'),
                icon: Icons.directions_walk,
                title: 'Steps',
                subtitle: stepsSubtitle,
                onTap: () =>
                    _pick(const _LogSheetAction(_LogSheetActionKind.steps)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LogSheetRow extends StatelessWidget {
  final Key rowKey;
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  const _LogSheetRow({
    required this.rowKey,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final label = subtitle != null && subtitle!.isNotEmpty
        ? '$title. $subtitle.'
        : title;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        key: rowKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: OrangeColors.raised,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, size: 22, color: OrangeColors.text),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, style: OrangeTypography.rowTitle),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(subtitle!, style: OrangeTypography.rowSubtitle),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NextSection extends StatelessWidget {
  final DateTime now;
  final DateTime today;
  final AsyncValue<DailySummary> summaryAsync;
  final AsyncValue<List<Meal>> mealsAsync;
  final AsyncValue<List<Meal>> recentsAsync;
  final AsyncValue<List<WeightLogEntry>> weightHistoryAsync;
  final AsyncValue<WeightLogEntry?> latestWeightAsync;
  final AsyncValue<List<Routine>> routinesAsync;
  final AsyncValue<WorkoutSession?> activeSessionAsync;
  final AsyncValue<List<WorkoutSession>> workoutsHistoryAsync;
  final AsyncValue<List<MuscleRecovery>> recoveryAsync;
  final AsyncValue<List<StepDay>> stepsAsync;
  final int? stepGoal;
  final bool isStartingWorkout;
  final ValueChanged<WorkoutSession> onResumeWorkout;
  final ValueChanged<Routine> onStartRoutine;
  final VoidCallback onBuildRoutine;
  final VoidCallback onLogWeight;
  final ValueChanged<MealType> onAddMeal;
  final void Function(Meal meal, MealType mealType) onRepeatMeal;
  final ValueChanged<int?> onAddSteps;
  final VoidCallback onOpenReviews;
  final VoidCallback onRetryWeight;
  final VoidCallback onRetryRoutines;
  final VoidCallback onRetryActive;
  final VoidCallback onRetryWorkoutHistory;
  final VoidCallback onRetryRecents;
  final VoidCallback onRetrySteps;

  const _NextSection({
    required this.now,
    required this.today,
    required this.summaryAsync,
    required this.mealsAsync,
    required this.recentsAsync,
    required this.weightHistoryAsync,
    required this.latestWeightAsync,
    required this.routinesAsync,
    required this.activeSessionAsync,
    required this.workoutsHistoryAsync,
    required this.recoveryAsync,
    required this.stepsAsync,
    required this.stepGoal,
    required this.isStartingWorkout,
    required this.onResumeWorkout,
    required this.onStartRoutine,
    required this.onBuildRoutine,
    required this.onLogWeight,
    required this.onAddMeal,
    required this.onRepeatMeal,
    required this.onAddSteps,
    required this.onOpenReviews,
    required this.onRetryWeight,
    required this.onRetryRoutines,
    required this.onRetryActive,
    required this.onRetryWorkoutHistory,
    required this.onRetryRecents,
    required this.onRetrySteps,
  });

  @override
  Widget build(BuildContext context) {
    final eveningPrimary = isEveningReviewPrimary(now);
    final loadedMeals = (!mealsAsync.isLoading && !mealsAsync.hasError)
        ? mealsAsync.asData?.value
        : null;
    final mealType = resolveNextMealType(
      localNow: now,
      today: today,
      meals: loadedMeals,
    );
    final summary = summaryAsync.asData?.value;
    final mealSubtitle = summary != null
        ? formatNextMealSubtitle(summary)
        : null;
    final recents = recentsAsync.asData?.value ?? const <Meal>[];

    // Order: Resume (always first), Weigh in, Workout, Meal, Steps, Review my day.
    final entries = <Widget>[];

    // Workout slot (Resume goes first when active; otherwise Weigh in precedes Start).
    final activeSession = activeSessionAsync.asData?.value;
    final routines = routinesAsync.asData?.value;
    final workoutHistory = workoutsHistoryAsync.asData?.value;
    final recovery = recoveryAsync.asData?.value;

    Widget? workoutWidget;
    var workoutIsResume = false;
    if (activeSessionAsync.hasError) {
      workoutWidget = ErrorBanner(
        userMessageFor(activeSessionAsync.error!),
        onRetry: onRetryActive,
      );
    } else if (activeSession != null && routines != null) {
      final data = buildTodayWorkoutNext(
        today: today,
        routines: routines,
        history: workoutHistory ?? const [],
        activeSession: activeSession,
        recovery: recovery,
      );
      if (data != null) {
        workoutIsResume = true;
        workoutWidget = _NextActionRow(
          rowKey: const Key('today-next-workout'),
          title: data.title,
          subtitle: data.subtitle,
          buttonLabel: data.buttonLabel,
          primary: !eveningPrimary,
          semanticsLabel: _nextRowSentence(
            data.title,
            data.subtitle,
            data.buttonLabel,
          ),
          onPressed: isStartingWorkout
              ? null
              : () => onResumeWorkout(data.activeSession!),
        );
      }
    } else if (activeSession != null && routinesAsync.hasError) {
      workoutWidget = ErrorBanner(
        userMessageFor(routinesAsync.error!),
        onRetry: onRetryRoutines,
      );
    } else if (!activeSessionAsync.hasValue) {
      workoutWidget = const _NextRowSkeleton(
        key: Key('today-next-workout-skeleton'),
      );
    } else if (routinesAsync.hasError) {
      workoutWidget = ErrorBanner(
        userMessageFor(routinesAsync.error!),
        onRetry: onRetryRoutines,
      );
    } else if (workoutsHistoryAsync.hasError) {
      workoutWidget = ErrorBanner(
        userMessageFor(workoutsHistoryAsync.error!),
        onRetry: onRetryWorkoutHistory,
      );
    } else if (routines != null && workoutHistory != null) {
      final data = buildTodayWorkoutNext(
        today: today,
        routines: routines,
        history: workoutHistory,
        activeSession: null,
        recovery: recovery,
      );
      if (data != null) {
        workoutWidget = _NextActionRow(
          rowKey: const Key('today-next-workout'),
          title: data.title,
          subtitle: data.subtitle,
          buttonLabel: data.buttonLabel,
          primary: !eveningPrimary,
          semanticsLabel: _nextRowSentence(
            data.title,
            data.subtitle,
            data.buttonLabel,
          ),
          onPressed: isStartingWorkout
              ? null
              : () {
                  if (data.kind == TodayWorkoutNextKind.buildRoutine) {
                    onBuildRoutine();
                  } else if (data.routine != null) {
                    onStartRoutine(data.routine!);
                  }
                },
        );
      }
    } else {
      workoutWidget = const _NextRowSkeleton(
        key: Key('today-next-workout-skeleton'),
      );
    }

    // Weigh in slot.
    Widget? weighInWidget;
    if (weightHistoryAsync.hasError) {
      weighInWidget = ErrorBanner(
        userMessageFor(weightHistoryAsync.error!),
        onRetry: onRetryWeight,
      );
    } else if (weightHistoryAsync.hasValue) {
      final weighData = buildTodayWeighInNext(
        today: today,
        history: weightHistoryAsync.value!,
        latest: latestWeightAsync.asData?.value,
      );
      if (weighData != null) {
        weighInWidget = _NextActionRow(
          rowKey: const Key('today-next-weigh'),
          title: weighData.title,
          subtitle: weighData.subtitle,
          buttonLabel: 'Log',
          primary: false,
          semanticsLabel: _nextRowSentence(
            weighData.title,
            weighData.subtitle,
            'Log',
          ),
          onPressed: onLogWeight,
        );
      }
    } else {
      weighInWidget = const _NextRowSkeleton(
        key: Key('today-next-weigh-skeleton'),
      );
    }

    if (workoutIsResume && workoutWidget != null) {
      entries.add(workoutWidget);
      if (weighInWidget != null) entries.add(weighInWidget);
    } else {
      if (weighInWidget != null) entries.add(weighInWidget);
      if (workoutWidget != null) entries.add(workoutWidget);
    }

    // Meal slot.
    entries.add(
      Column(
        key: const Key('today-next-meal'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _NextActionRow(
            title: mealType.formLabel,
            subtitle: mealSubtitle,
            buttonLabel: 'Add',
            primary: false,
            semanticsLabel: _nextRowSentence(
              mealType.formLabel,
              mealSubtitle,
              'Add',
            ),
            onPressed: () => onAddMeal(mealType),
          ),
          if (recentsAsync.hasError) ...[
            const SizedBox(height: 10),
            ErrorBanner(
              userMessageFor(recentsAsync.error!),
              onRetry: onRetryRecents,
            ),
          ] else if (recents.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final meal in recents.take(2))
                  _RepeatMealChip(
                    meal: meal,
                    onTap: () => onRepeatMeal(meal, mealType),
                  ),
              ],
            ),
          ],
        ],
      ),
    );

    // Steps slot.
    if (stepsAsync.hasError) {
      entries.add(
        ErrorBanner(userMessageFor(stepsAsync.error!), onRetry: onRetrySteps),
      );
    } else if (stepsAsync.hasValue) {
      final stepsData = buildTodayStepsNext(
        today: today,
        steps: stepsAsync.value!,
        stepGoal: stepGoal,
      );
      entries.add(
        _NextActionRow(
          rowKey: const Key('today-next-steps'),
          title: stepsData.title,
          subtitle: stepsData.subtitle,
          progress: stepsData.progress,
          buttonLabel: 'Add',
          primary: false,
          semanticsLabel: _nextRowSentence(
            stepsData.title,
            stepsData.subtitle,
            'Add',
          ),
          onPressed: () => onAddSteps(stepsData.loggedSteps),
        ),
      );
    } else {
      entries.add(
        const _NextRowSkeleton(key: Key('today-next-steps-skeleton')),
      );
    }

    // Review my day slot.
    entries.add(_ReviewDayRow(primary: eveningPrimary, onTap: onOpenReviews));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Semantics(
            header: true,
            child: Text(
              'Next',
              style: OrangeTypography.cardSubtitle.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 20),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: OrangeColors.card,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0) ...[
                  const SizedBox(height: 12),
                  const Divider(
                    height: 1,
                    thickness: 1,
                    color: OrangeColors.divider,
                  ),
                  const SizedBox(height: 12),
                ],
                entries[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

String _nextRowSentence(String title, String? subtitle, String action) {
  if (subtitle == null || subtitle.isEmpty) return '$title. $action.';
  return '$title, $subtitle. $action.';
}

class _NextActionRow extends StatelessWidget {
  final Key? rowKey;
  final String title;
  final String? subtitle;
  final double? progress;
  final String buttonLabel;
  final bool primary;
  final String semanticsLabel;
  final VoidCallback? onPressed;

  const _NextActionRow({
    this.rowKey,
    required this.title,
    this.subtitle,
    this.progress,
    required this.buttonLabel,
    required this.primary,
    required this.semanticsLabel,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final stack = MediaQuery.textScalerOf(context).scale(1.0) >= 1.6;
    final button = primary
        ? FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: OrangeColors.accent,
              foregroundColor: OrangeColors.onAccent,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              shape: const StadiumBorder(),
              textStyle: OrangeTypography.rowTitle,
            ),
            child: Text(buttonLabel),
          )
        : OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              foregroundColor: OrangeColors.text,
              side: const BorderSide(color: OrangeColors.outline),
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              shape: const StadiumBorder(),
              textStyle: OrangeTypography.rowTitle,
            ),
            child: Text(buttonLabel),
          );

    final textBlock = Semantics(
      label: semanticsLabel,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: OrangeTypography.rowTitle),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(subtitle!, style: OrangeTypography.rowSubtitle),
          ],
          if (progress != null) ...[
            const SizedBox(height: 8),
            Padding(
              padding: EdgeInsets.only(right: stack ? 0 : 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: OrangeColors.divider,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    OrangeColors.accent,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    if (stack) {
      return Column(
        key: rowKey,
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [textBlock, const SizedBox(height: 12), button],
      );
    }

    return Row(
      key: rowKey,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: textBlock),
        const SizedBox(width: 12),
        button,
      ],
    );
  }
}

class _NextRowSkeleton extends StatelessWidget {
  const _NextRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final stack = MediaQuery.textScalerOf(context).scale(1.0) >= 1.6;
    final lines = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 120,
          height: 16,
          decoration: BoxDecoration(
            color: OrangeColors.raised,
            borderRadius: BorderRadius.circular(6),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          width: 180,
          height: 12,
          decoration: BoxDecoration(
            color: OrangeColors.raised,
            borderRadius: BorderRadius.circular(6),
          ),
        ),
      ],
    );
    final pill = Container(
      width: 72,
      height: 48,
      decoration: BoxDecoration(
        color: OrangeColors.raised,
        borderRadius: BorderRadius.circular(24),
      ),
    );

    return Semantics(
      label: 'Loading',
      excludeSemantics: true,
      child: stack
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [lines, const SizedBox(height: 12), pill],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: lines),
                const SizedBox(width: 12),
                pill,
              ],
            ),
    );
  }
}

class _RepeatMealChip extends StatelessWidget {
  final Meal meal;
  final VoidCallback onTap;

  const _RepeatMealChip({required this.meal, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Repeat ${meal.name}',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: OrangeColors.outline),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.replay,
                  size: 16,
                  color: OrangeColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    meal.name,
                    style: OrangeTypography.rowSubtitle.copyWith(
                      color: OrangeColors.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReviewDayRow extends StatelessWidget {
  final bool primary;
  final VoidCallback onTap;

  const _ReviewDayRow({required this.primary, required this.onTap});

  @override
  Widget build(BuildContext context) {
    const title = 'Review my day';
    const subtitle = "AI reviews of today's workout and meals";

    if (primary) {
      return _NextActionRow(
        rowKey: const Key('today-next-review'),
        title: title,
        subtitle: subtitle,
        buttonLabel: 'Review',
        primary: true,
        semanticsLabel: '$title, $subtitle. Review.',
        onPressed: onTap,
      );
    }

    return Semantics(
      button: true,
      label: '$title, $subtitle. Open AI reviews.',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        key: const Key('today-next-review'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, style: OrangeTypography.rowTitle),
                      const SizedBox(height: 2),
                      Text(subtitle, style: OrangeTypography.rowSubtitle),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                const Icon(
                  Icons.chevron_right,
                  color: OrangeColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

double _measureLoggedTimeColumnWidth(
  BuildContext context,
  TextStyle style, {
  Iterable<DateTime> itemTimes = const [],
}) {
  final loc = MaterialLocalizations.of(context);
  final use24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
  final textScaler = MediaQuery.textScalerOf(context);
  final textDirection = Directionality.of(context);
  final samples = <String>{
    for (final tod in const [
      TimeOfDay(hour: 0, minute: 59),
      TimeOfDay(hour: 10, minute: 48),
      TimeOfDay(hour: 12, minute: 59),
      TimeOfDay(hour: 22, minute: 48),
      TimeOfDay(hour: 23, minute: 59),
    ])
      loc.formatTimeOfDay(tod, alwaysUse24HourFormat: use24Hour),
    for (final t in itemTimes)
      loc.formatTimeOfDay(
        TimeOfDay.fromDateTime(t),
        alwaysUse24HourFormat: use24Hour,
      ),
  };
  var maxWidth = 46.0;
  for (final sample in samples) {
    final painter = TextPainter(
      text: TextSpan(text: sample, style: style),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    if (painter.width > maxWidth) {
      maxWidth = painter.width;
    }
  }
  return maxWidth.ceilToDouble();
}

class _LoggedRow extends StatelessWidget {
  final TodayLoggedItem item;
  final double timeColumnWidth;
  final VoidCallback onTap;

  const _LoggedRow({
    required this.item,
    required this.timeColumnWidth,
    required this.onTap,
  });

  IconData _iconFor(TodayLoggedItemKind kind) {
    return switch (kind) {
      TodayLoggedItemKind.weighIn => Icons.monitor_weight_outlined,
      TodayLoggedItemKind.meal => Icons.restaurant_outlined,
      TodayLoggedItemKind.workout => Icons.fitness_center,
      TodayLoggedItemKind.cardio => Icons.directions_run,
    };
  }

  @override
  Widget build(BuildContext context) {
    final stack = MediaQuery.textScalerOf(context).scale(1.0) >= 1.6;
    final timeStyle = OrangeTypography.rowSubtitle.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final timeText = item.time != null
        ? MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(item.time!),
            alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
          )
        : null;

    final sentenceParts = <String>[
      ?timeText,
      item.title,
      ?item.subtitle,
      if (item.isEstimate) 'Estimate',
      '${item.actionHint}.',
    ];

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (stack && timeText != null) ...[
          Text(timeText, style: timeStyle),
          const SizedBox(height: 2),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(item.title, style: OrangeTypography.rowTitle),
            if (item.isEstimate)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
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
        if (item.subtitle != null) ...[
          const SizedBox(height: 2),
          Text(item.subtitle!, style: OrangeTypography.rowSubtitle),
        ],
      ],
    );

    return Semantics(
      button: true,
      label: sentenceParts.join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: stack
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          _iconFor(item.kind),
                          size: 22,
                          color: OrangeColors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: details),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: timeColumnWidth,
                        child: Text(
                          timeText ?? '',
                          maxLines: 1,
                          softWrap: false,
                          style: timeStyle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Icon(
                        _iconFor(item.kind),
                        size: 22,
                        color: OrangeColors.textSecondary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: details),
                    ],
                  ),
          ),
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
          ProfileInitialAvatar(initial: initial, onTap: onProfileTap),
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
                onTap: () => onSelect(day.date),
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

          double? primaryMinHeight;
          double? captionMinHeight;
          if (!shouldStack) {
            final colWidth = (constraints.maxWidth - 20) / 2;
            final textDirection = Directionality.of(context);
            final textScaler = MediaQuery.textScalerOf(context);
            final locale = Localizations.maybeLocaleOf(context);
            final defaultStyle = DefaultTextStyle.of(context).style;
            final primaryPainter = TextPainter(
              text: TextSpan(
                text: '0',
                style: defaultStyle.merge(OrangeTypography.heroNumber),
              ),
              textDirection: textDirection,
              textScaler: textScaler,
              locale: locale,
              maxLines: 1,
            )..layout();
            primaryMinHeight = primaryPainter.height;
            primaryPainter.dispose();

            final captionStyle = defaultStyle.merge(
              OrangeTypography.heroStatLabel,
            );
            double measureCaption(String text) {
              final tp = TextPainter(
                text: TextSpan(text: text, style: captionStyle),
                textDirection: textDirection,
                textScaler: textScaler,
                locale: locale,
              )..layout(maxWidth: colWidth);
              final h = tp.height;
              tp.dispose();
              return h;
            }

            captionMinHeight = math.max(
              measureCaption(data.calories.secondary),
              measureCaption(data.protein.secondary),
            );
          }

          final kcalBlock = _HeroFigureBlock(
            figure: data.calories,
            primaryMinHeight: primaryMinHeight,
            captionMinHeight: captionMinHeight,
          );
          final proteinBlock = _HeroFigureBlock(
            figure: data.protein,
            primaryMinHeight: primaryMinHeight,
            captionMinHeight: captionMinHeight,
          );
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
  final double? primaryMinHeight;
  final double? captionMinHeight;

  const _HeroFigureBlock({
    required this.figure,
    this.primaryMinHeight,
    this.captionMinHeight,
  });

  @override
  Widget build(BuildContext context) {
    final primaryWidget = OrangeHeroNumber(text: figure.primary);
    final captionWidget = Text(
      figure.secondary,
      style: OrangeTypography.heroStatLabel,
    );
    return Semantics(
      container: true,
      label: figure.semanticsLabel,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (primaryMinHeight != null)
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: primaryMinHeight!),
              child: Align(
                alignment: Alignment.bottomLeft,
                widthFactor: 1.0,
                child: primaryWidget,
              ),
            )
          else
            primaryWidget,
          const SizedBox(height: 4),
          if (captionMinHeight != null)
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: captionMinHeight!),
              child: captionWidget,
            )
          else
            captionWidget,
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
