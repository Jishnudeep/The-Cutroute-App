import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/confirm_destructive.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_bottom_nav.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_card.dart';
import '../core/widgets/kinetic_input.dart';
import '../features/cardio/cardio_logic.dart';
import '../features/cardio/cardio_models.dart';
import '../features/cardio/cardio_providers.dart';
import '../features/cardio/cardio_validation.dart';

class CardioTrackingScreen extends ConsumerStatefulWidget {
  const CardioTrackingScreen({super.key});

  @override
  ConsumerState<CardioTrackingScreen> createState() =>
      _CardioTrackingScreenState();
}

class _CardioTrackingScreenState extends ConsumerState<CardioTrackingScreen>
    with WidgetsBindingObserver {
  Timer? _midnightTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnightTick();
    Future.microtask(() {
      if (!mounted) return;
      ref.read(cardioControllerProvider.notifier).onTabEntered();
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
        ref.read(cardioControllerProvider.notifier).syncClockIfNeeded(),
      );
      setState(() {});
    }
  }

  void _scheduleMidnightTick() {
    _midnightTimer?.cancel();
    final now = ref.read(cardioClockProvider)();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    final delay =
        nextMidnight.difference(now) + const Duration(milliseconds: 50);
    if (delay.isNegative) return;
    _midnightTimer = Timer(delay, () {
      if (!mounted) return;
      _scheduleMidnightTick();
      unawaited(
        ref.read(cardioControllerProvider.notifier).syncClockIfNeeded(),
      );
      setState(() {});
    });
  }

  Future<void> _openStepsSheet(DateTime day, {int? existingSteps}) async {
    final today = stripTime(ref.read(cardioClockProvider)());
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) =>
          _StepsSheet(day: day, today: today, initialSteps: existingSteps),
    );
  }

  Future<void> _confirmAndDelete(CardioSession session) async {
    final titleName = session.activityType?.label ?? 'Other';
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete $titleName session?',
      message: 'This removes it from your log.',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    await ref.read(cardioControllerProvider.notifier).deleteSession(session);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(cardioControllerProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceContainerLow,
        scrolledUnderElevation: 0,
        elevation: 0,
        title: Text(
          'Cardio',
          style: AppTypography.titleLarge.copyWith(
            color: AppColors.tertiary,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                color: AppColors.tertiary,
                onRefresh: () =>
                    ref.read(cardioControllerProvider.notifier).refresh(),
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _StepsTodaySection(
                        state: state,
                        onOpenSheet: (existing) => _openStepsSheet(
                          state.today,
                          existingSteps: existing,
                        ),
                        onRetry: () => ref
                            .read(cardioControllerProvider.notifier)
                            .loadSteps(keepExisting: state.steps != null),
                      ),
                      const SizedBox(height: 20),
                      _LastSevenDaysSection(
                        state: state,
                        onTapDaySteps: (day) =>
                            _openStepsSheet(day.date, existingSteps: day.steps),
                      ),
                      const SizedBox(height: 20),
                      _RecentSessionsSection(
                        state: state,
                        onRetryLoad: () => ref
                            .read(cardioControllerProvider.notifier)
                            .loadSessions(),
                        onRetryRefresh: () => ref
                            .read(cardioControllerProvider.notifier)
                            .refreshSessions(),
                        onDelete: _confirmAndDelete,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: KineticButton(
                text: 'Log a session',
                variant: KineticButtonVariant.cardio,
                onPressed: () => context.push('/cardio/session'),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: const KineticBottomNav(currentIndex: 3),
    );
  }
}

class _StepsTodaySection extends StatelessWidget {
  final CardioState state;
  final void Function(int? existingSteps) onOpenSheet;
  final VoidCallback onRetry;

  const _StepsTodaySection({
    required this.state,
    required this.onOpenSheet,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final stepsList = state.steps;
    final todaySteps = stepsForDay(stepsList, state.today);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.stepsError != null) ...[
          ErrorBanner(userMessageFor(state.stepsError!), onRetry: onRetry),
          const SizedBox(height: 12),
        ],
        if (state.stepsLoading && stepsList == null)
          const KineticCard(
            padding: EdgeInsets.all(20),
            child: Center(
              child: CircularProgressIndicator(color: AppColors.tertiary),
            ),
          )
        else if (stepsList != null)
          KineticCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Steps today',
                  style: AppTypography.titleMedium.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    if (todaySteps != null)
                      Text(
                        '${formatCommaInt(todaySteps)} ${todaySteps == 1 ? 'step' : 'steps'}',
                        style: AppTypography.headlineMedium.copyWith(
                          color: AppColors.onSurface,
                          fontWeight: FontWeight.bold,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      )
                    else
                      Text(
                        'No steps typed in for today.',
                        style: AppTypography.bodyLarge,
                      ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        foregroundColor: AppColors.tertiary,
                        side: const BorderSide(color: AppColors.outline),
                      ),
                      onPressed: () => onOpenSheet(todaySteps),
                      child: Text(todaySteps != null ? 'Change' : 'Add steps'),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _LastSevenDaysSection extends StatelessWidget {
  final CardioState state;
  final void Function(CardioDaySummary day) onTapDaySteps;

  const _LastSevenDaysSection({
    required this.state,
    required this.onTapDaySteps,
  });

  @override
  Widget build(BuildContext context) {
    final hasSessions = state.sessions != null;
    final hasSteps = state.steps != null;
    if (!hasSessions && !hasSteps) {
      return const SizedBox.shrink();
    }

    final summary = buildCardioWeekSummary(
      sessions: state.sessions ?? const [],
      steps: state.steps ?? const [],
      today: state.today,
    );
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final useVerticalList = textScale > 1.35;
    final caloriesCopy = hasSessions
        ? formatWeekCaloriesCopy(
            caloriesTotal: summary.caloriesBurnedTotal,
            sessionCount: summary.caloriesSessionCount,
          )
        : null;

    return KineticCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Last 7 days',
            style: AppTypography.titleMedium.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 14),
          if (useVerticalList)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < summary.days.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _WeekDayListRow(
                    day: summary.days[i],
                    today: state.today,
                    maxDayMinutes: summary.maxDayMinutes,
                    hasSessions: hasSessions,
                    hasSteps: hasSteps,
                    onTap: () => onTapDaySteps(summary.days[i]),
                  ),
                ],
              ],
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < summary.days.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    _WeekDayColumn(
                      day: summary.days[i],
                      today: state.today,
                      maxDayMinutes: summary.maxDayMinutes,
                      hasSessions: hasSessions,
                      hasSteps: hasSteps,
                      columnWidth: textScale > 1.15 ? 116 : 96,
                      onTap: () => onTapDaySteps(summary.days[i]),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: AppColors.outlineVariant),
          const SizedBox(height: 12),
          if (hasSessions)
            Text(
              formatWeekMinutesSummary(
                summary.totalMinutes,
                summary.totalSessions,
              ),
              style: AppTypography.bodyLarge.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          if (hasSteps) ...[
            if (hasSessions) const SizedBox(height: 4),
            Text(
              formatWeekStepsSummary(
                summary.totalSteps,
                summary.stepsDaysEntered,
              ),
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
          if (caloriesCopy != null) ...[
            const SizedBox(height: 8),
            Text(caloriesCopy, style: AppTypography.bodySmall),
          ],
        ],
      ),
    );
  }
}

class _WeekDayColumn extends StatelessWidget {
  final CardioDaySummary day;
  final DateTime today;
  final int maxDayMinutes;
  final bool hasSessions;
  final bool hasSteps;
  final double columnWidth;
  final VoidCallback onTap;

  const _WeekDayColumn({
    required this.day,
    required this.today,
    required this.maxDayMinutes,
    required this.hasSessions,
    required this.hasSteps,
    required this.columnWidth,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isToday = day.date == today;
    final dayTitle = isToday ? 'Today' : formatShortDayName(day.date);
    final barHeight = (day.cardioMinutes > 0 && maxDayMinutes > 0)
        ? (64.0 * day.cardioMinutes / maxDayMinutes).clamp(6.0, 64.0)
        : 0.0;

    return Semantics(
      key: Key('week-day-${day.wireDate}'),
      button: true,
      label: formatWeekDaySemanticsLabel(day),
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: isToday
            ? AppColors.surfaceContainerHighest
            : AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: columnWidth,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  dayTitle,
                  textAlign: TextAlign.center,
                  style: AppTypography.bodySmall.copyWith(
                    color: isToday ? AppColors.tertiary : AppColors.onSurface,
                    fontWeight: isToday ? FontWeight.bold : FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                if (hasSessions)
                  SizedBox(
                    height: 64,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: day.cardioMinutes > 0
                          ? Container(
                              width: 18,
                              height: barHeight,
                              decoration: BoxDecoration(
                                color: AppColors.tertiary,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            )
                          : Text(
                              'None',
                              textAlign: TextAlign.center,
                              style: AppTypography.bodySmall,
                            ),
                    ),
                  ),
                if (hasSessions) ...[
                  const SizedBox(height: 6),
                  Text(
                    day.cardioMinutes > 0
                        ? '${formatCommaInt(day.cardioMinutes)} min'
                        : '0 min',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodySmall.copyWith(
                      color: day.cardioMinutes > 0
                          ? AppColors.onSurface
                          : AppColors.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                if (hasSteps)
                  Text(
                    day.steps != null
                        ? '${formatCommaInt(day.steps!)} ${day.steps == 1 ? 'step' : 'steps'}'
                        : 'Not typed in',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodySmall.copyWith(
                      color: day.steps != null
                          ? AppColors.tertiary
                          : AppColors.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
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

class _WeekDayListRow extends StatelessWidget {
  final CardioDaySummary day;
  final DateTime today;
  final int maxDayMinutes;
  final bool hasSessions;
  final bool hasSteps;
  final VoidCallback onTap;

  const _WeekDayListRow({
    required this.day,
    required this.today,
    required this.maxDayMinutes,
    required this.hasSessions,
    required this.hasSteps,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final share = (day.cardioMinutes > 0 && maxDayMinutes > 0)
        ? (day.cardioMinutes / maxDayMinutes).clamp(0.05, 1.0)
        : 0.0;

    return Semantics(
      key: Key('week-day-${day.wireDate}'),
      button: true,
      label: formatWeekDaySemanticsLabel(day),
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    formatDayLabel(day.date, today),
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (hasSessions) ...[
                    const SizedBox(height: 6),
                    if (day.cardioMinutes > 0) ...[
                      Text(
                        '${formatCommaInt(day.cardioMinutes)} min',
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: share,
                          minHeight: 8,
                          backgroundColor: AppColors.surfaceContainerHighest,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            AppColors.tertiary,
                          ),
                        ),
                      ),
                    ] else
                      Text('None', style: AppTypography.bodySmall),
                  ],
                  if (hasSteps) ...[
                    const SizedBox(height: 6),
                    Text(
                      day.steps != null
                          ? '${formatCommaInt(day.steps!)} ${day.steps == 1 ? 'step' : 'steps'}'
                          : 'Not typed in',
                      style: AppTypography.bodySmall.copyWith(
                        color: day.steps != null
                            ? AppColors.tertiary
                            : AppColors.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentSessionsSection extends StatelessWidget {
  final CardioState state;
  final VoidCallback onRetryLoad;
  final VoidCallback onRetryRefresh;
  final void Function(CardioSession session) onDelete;

  const _RecentSessionsSection({
    required this.state,
    required this.onRetryLoad,
    required this.onRetryRefresh,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final sessionsList = state.sessions;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Recent sessions',
          style: AppTypography.titleMedium.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        if (state.sessionsLoading && sessionsList == null)
          const KineticCard(
            padding: EdgeInsets.all(20),
            child: Center(
              child: CircularProgressIndicator(color: AppColors.tertiary),
            ),
          )
        else if (state.sessionsLoadError != null && sessionsList == null)
          ErrorBanner(
            userMessageFor(state.sessionsLoadError!),
            onRetry: onRetryLoad,
          )
        else if (sessionsList != null) ...[
          if (state.sessionsActionError != null) ...[
            ErrorBanner(
              userMessageFor(state.sessionsActionError!),
              onRetry: state.canRetrySessionsActionError
                  ? onRetryRefresh
                  : null,
            ),
            const SizedBox(height: 12),
          ],
          Builder(
            builder: (context) {
              final recent = filterRecentSessions(sessionsList, state.today);
              if (recent.isEmpty) {
                return KineticCard(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    'No sessions in the last 30 days. Log your first one.',
                    style: AppTypography.bodyLarge,
                  ),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final session in recent)
                    _SessionRowCard(
                      session: session,
                      today: state.today,
                      onDelete: () => onDelete(session),
                    ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

class _SessionRowCard extends StatelessWidget {
  final CardioSession session;
  final DateTime today;
  final VoidCallback onDelete;

  const _SessionRowCard({
    required this.session,
    required this.today,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final typeLabel = session.activityType?.label ?? 'Other';
    final dayLabel = formatDayLabel(parseWireDate(session.date), today);
    final details = <String>[
      dayLabel,
      if (session.intensity != null) session.intensity!.label,
      if (session.distanceKm != null)
        '${formatDistanceKm(session.distanceKm!)} km',
      if (session.caloriesBurned != null)
        '${formatCommaInt(session.caloriesBurned!)} kcal',
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: KineticCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$typeLabel, ${session.durationMinutes} min',
                    style: AppTypography.bodyLarge.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    details.join(' · '),
                    style: AppTypography.bodyMedium.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Delete $typeLabel session',
              color: AppColors.onSurfaceVariant,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

class _StepsSheet extends ConsumerStatefulWidget {
  final DateTime day;
  final DateTime today;
  final int? initialSteps;

  const _StepsSheet({
    required this.day,
    required this.today,
    this.initialSteps,
  });

  @override
  ConsumerState<_StepsSheet> createState() => _StepsSheetState();
}

class _StepsSheetState extends ConsumerState<_StepsSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialSteps?.toString() ?? '',
  );
  final _focusNode = FocusNode();
  bool _submitted = false;
  bool _touched = false;
  bool _isSaving = false;
  String? _saveError;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;
    setState(() {
      _submitted = true;
      _saveError = null;
    });
    final error = validateSteps(_controller.text);
    if (error != null) {
      _focusNode.requestFocus();
      return;
    }
    final count = int.parse(_controller.text.trim());
    // Capture controller before async boundary.
    final controller = ref.read(cardioControllerProvider.notifier);

    setState(() => _isSaving = true);
    try {
      await controller.saveSteps(stepCount: count, day: widget.day);
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route != null && route.isCurrent) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saveError = userMessageFor(e));
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dayLabel = formatDayLabel(widget.day, widget.today);
    final fieldError = (_touched || _submitted)
        ? validateSteps(_controller.text)
        : null;
    final viewInsets = MediaQuery.viewInsetsOf(context);

    return PopScope(
      canPop: !_isSaving,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: viewInsets.bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.85,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Steps for $dayLabel',
                    style: AppTypography.titleLarge.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "Type the number from your phone or watch. CutRoute doesn't read it for you.",
                    style: AppTypography.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  KineticInput(
                    label: 'Steps',
                    hintText: '0 to 100,000',
                    controller: _controller,
                    focusNode: _focusNode,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    errorText: fieldError,
                    onFocusChange: (focused) {
                      if (!focused) {
                        setState(() => _touched = true);
                      }
                    },
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _handleSave(),
                  ),
                  if (_saveError != null) ...[
                    const SizedBox(height: 12),
                    ErrorBanner(_saveError!, onRetry: _handleSave),
                  ],
                  const SizedBox(height: 16),
                  KineticButton(
                    text: 'Save',
                    variant: KineticButtonVariant.cardio,
                    isLoading: _isSaving,
                    onPressed: _handleSave,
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
