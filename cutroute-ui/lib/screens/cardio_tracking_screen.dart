import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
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
      enableDrag: false,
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

class _LastSevenDaysSection extends StatefulWidget {
  final CardioState state;
  final void Function(CardioDaySummary day) onTapDaySteps;

  const _LastSevenDaysSection({
    required this.state,
    required this.onTapDaySteps,
  });

  @override
  State<_LastSevenDaysSection> createState() => _LastSevenDaysSectionState();
}

class _LastSevenDaysSectionState extends State<_LastSevenDaysSection> {
  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_onSystemFontsChanged);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_onSystemFontsChanged);
    super.dispose();
  }

  void _onSystemFontsChanged() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
      return;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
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
          LayoutBuilder(
            builder: (context, constraints) {
              final displays = [
                for (final day in summary.days)
                  _WeekDayDisplay.fromSummary(context, day, state.today),
              ];
              final metrics = _measureWeekMetrics(
                context,
                displays: displays,
                cardInnerWidth: constraints.maxWidth,
                hasSessions: hasSessions,
                hasSteps: hasSteps,
                hasAnyBar: hasSessions && summary.maxDayMinutes > 0,
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < summary.days.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    _WeekDayRow(
                      day: summary.days[i],
                      display: displays[i],
                      metrics: metrics,
                      maxDayMinutes: summary.maxDayMinutes,
                      hasSessions: hasSessions,
                      hasSteps: hasSteps,
                      onTap: hasSteps
                          ? () => widget.onTapDaySteps(summary.days[i])
                          : null,
                    ),
                  ],
                ],
              );
            },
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

const double _weekMinBarWidth = 28.0;
const double _weekRowHorizontalPadding = 24.0;

enum _WeekLayoutMode { singleLine, twoLines, threeLines }

class _WeekDayDisplay {
  final bool isToday;
  final String dayTitle;
  final String minutesText;
  final String stepsText;
  final TextStyle dayStyle;
  final TextStyle minutesStyle;
  final TextStyle stepsStyle;

  const _WeekDayDisplay({
    required this.isToday,
    required this.dayTitle,
    required this.minutesText,
    required this.stepsText,
    required this.dayStyle,
    required this.minutesStyle,
    required this.stepsStyle,
  });

  factory _WeekDayDisplay.fromSummary(
    BuildContext context,
    CardioDaySummary day,
    DateTime today,
  ) {
    final isToday = day.date == today;
    return _WeekDayDisplay(
      isToday: isToday,
      dayTitle: isToday ? 'Today' : formatShortDayName(day.date),
      minutesText: day.cardioMinutes > 0
          ? '${formatCommaInt(day.cardioMinutes)} min'
          : 'None',
      stepsText: day.steps != null
          ? '${formatCommaInt(day.steps!)} ${day.steps == 1 ? 'step' : 'steps'}'
          : 'Not typed in',
      dayStyle: _resolveWeekTextStyle(
        context,
        AppTypography.bodyMedium.copyWith(
          color: isToday ? AppColors.tertiary : AppColors.onSurface,
          fontWeight: isToday ? FontWeight.bold : FontWeight.w600,
        ),
      ),
      minutesStyle: _resolveWeekTextStyle(
        context,
        AppTypography.bodySmall.copyWith(
          color: day.cardioMinutes > 0
              ? AppColors.onSurface
              : AppColors.onSurfaceVariant,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      stepsStyle: _resolveWeekTextStyle(
        context,
        AppTypography.bodySmall.copyWith(
          color: day.steps != null
              ? AppColors.tertiary
              : AppColors.onSurfaceVariant,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

TextStyle _resolveWeekTextStyle(BuildContext context, TextStyle style) {
  var resolved = DefaultTextStyle.of(context).style.merge(style);
  if (MediaQuery.boldTextOf(context)) {
    resolved = resolved.merge(const TextStyle(fontWeight: FontWeight.bold));
  }
  return resolved.copyWith(inherit: false);
}

class _WeekColumnMetrics {
  final double dayWidth;
  final double minutesWidth;
  final double stepsWidth;
  final _WeekLayoutMode mode;
  final double rowMaxWidth;
  final bool hasAnyBar;

  const _WeekColumnMetrics({
    required this.dayWidth,
    required this.minutesWidth,
    required this.stepsWidth,
    required this.mode,
    required this.rowMaxWidth,
    required this.hasAnyBar,
  });
}

double _measureWeekTextWidth(
  BuildContext context,
  String text,
  TextStyle style,
) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    maxLines: 1,
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
  )..layout();
  return painter.width.ceilToDouble();
}

_WeekColumnMetrics _measureWeekMetrics(
  BuildContext context, {
  required List<_WeekDayDisplay> displays,
  required double cardInnerWidth,
  required bool hasSessions,
  required bool hasSteps,
  required bool hasAnyBar,
}) {
  final rowMaxWidth = math.max(0.0, cardInnerWidth - _weekRowHorizontalPadding);
  final textScale = MediaQuery.textScalerOf(context).scale(1.0);

  var dayWidth = 52.0 * textScale;
  var minutesWidth = 0.0;
  var stepsWidth = 0.0;

  for (final d in displays) {
    dayWidth = math.max(
      dayWidth,
      _measureWeekTextWidth(context, d.dayTitle, d.dayStyle),
    );
    if (hasSessions) {
      minutesWidth = math.max(
        minutesWidth,
        _measureWeekTextWidth(context, d.minutesText, d.minutesStyle),
      );
    }
    if (hasSteps) {
      stepsWidth = math.max(
        stepsWidth,
        _measureWeekTextWidth(context, d.stepsText, d.stepsStyle),
      );
    }
  }

  var requiredSingleLine = dayWidth;
  if (hasSessions) {
    requiredSingleLine += 8 + minutesWidth;
    if (hasAnyBar) {
      requiredSingleLine += 8 + _weekMinBarWidth;
    }
  }
  if (hasSteps) {
    requiredSingleLine += 10 + stepsWidth;
  }

  final _WeekLayoutMode mode;
  if (requiredSingleLine <= rowMaxWidth) {
    mode = _WeekLayoutMode.singleLine;
  } else {
    final requiredSecondLine =
        (hasSessions
            ? (hasAnyBar ? _weekMinBarWidth + 8 : 0.0) + minutesWidth
            : 0.0) +
        (hasSessions && hasSteps ? 10.0 : 0.0) +
        (hasSteps ? stepsWidth : 0.0);
    if (requiredSecondLine <= rowMaxWidth) {
      mode = _WeekLayoutMode.twoLines;
    } else {
      mode = _WeekLayoutMode.threeLines;
    }
  }

  return _WeekColumnMetrics(
    dayWidth: dayWidth,
    minutesWidth: minutesWidth,
    stepsWidth: stepsWidth,
    mode: mode,
    rowMaxWidth: rowMaxWidth,
    hasAnyBar: hasAnyBar,
  );
}

class _WeekDayRow extends StatelessWidget {
  final CardioDaySummary day;
  final _WeekDayDisplay display;
  final _WeekColumnMetrics metrics;
  final int maxDayMinutes;
  final bool hasSessions;
  final bool hasSteps;
  final VoidCallback? onTap;

  const _WeekDayRow({
    required this.day,
    required this.display,
    required this.metrics,
    required this.maxDayMinutes,
    required this.hasSessions,
    required this.hasSteps,
    required this.onTap,
  });

  List<Widget> _buildMinutesRowChildren({
    required Widget barSlot,
    required Widget minutesWidget,
    required double minutesWidth,
  }) {
    return [
      if (metrics.hasAnyBar) ...[
        Expanded(child: barSlot),
        const SizedBox(width: 8),
      ] else
        const Spacer(),
      SizedBox(
        width: minutesWidth,
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: minutesWidget,
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final share = (day.cardioMinutes > 0 && maxDayMinutes > 0)
        ? (day.cardioMinutes / maxDayMinutes).clamp(0.06, 1.0)
        : 0.0;

    final isCompactLines = metrics.mode != _WeekLayoutMode.threeLines;
    final dayWidget = Text(display.dayTitle, style: display.dayStyle);
    final minutesWidget = Text(
      display.minutesText,
      style: display.minutesStyle,
      maxLines: isCompactLines ? 1 : null,
      softWrap: isCompactLines ? false : null,
    );
    final stepsWidget = Text(
      display.stepsText,
      style: display.stepsStyle,
      maxLines: isCompactLines ? 1 : null,
      softWrap: isCompactLines ? false : null,
      textAlign: TextAlign.end,
    );
    final barWidget = ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: share,
        minHeight: 8,
        backgroundColor: AppColors.surfaceContainerLow,
        valueColor: const AlwaysStoppedAnimation<Color>(AppColors.tertiary),
      ),
    );
    final barSlot = day.cardioMinutes > 0 ? barWidget : const SizedBox.shrink();

    final Widget rowContent;
    switch (metrics.mode) {
      case _WeekLayoutMode.singleLine:
        rowContent = Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(width: metrics.dayWidth, child: dayWidget),
            if (hasSessions) ...[
              const SizedBox(width: 8),
              ..._buildMinutesRowChildren(
                barSlot: barSlot,
                minutesWidget: minutesWidget,
                minutesWidth: metrics.minutesWidth,
              ),
            ] else
              const Spacer(),
            if (hasSteps) ...[
              const SizedBox(width: 10),
              SizedBox(
                width: metrics.stepsWidth,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: stepsWidget,
                ),
              ),
            ],
          ],
        );
      case _WeekLayoutMode.twoLines:
        rowContent = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            dayWidget,
            if (hasSessions || hasSteps) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (hasSessions)
                    ..._buildMinutesRowChildren(
                      barSlot: barSlot,
                      minutesWidget: minutesWidget,
                      minutesWidth: metrics.minutesWidth,
                    )
                  else
                    const Spacer(),
                  if (hasSteps) ...[
                    if (hasSessions) const SizedBox(width: 10),
                    SizedBox(
                      width: metrics.stepsWidth,
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: stepsWidget,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        );
      case _WeekLayoutMode.threeLines:
        final effectiveMinutesWidth = metrics.hasAnyBar
            ? math.min(
                metrics.minutesWidth,
                math.max(0.0, metrics.rowMaxWidth - _weekMinBarWidth - 8),
              )
            : math.min(metrics.minutesWidth, metrics.rowMaxWidth);
        rowContent = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            dayWidget,
            if (hasSessions) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: _buildMinutesRowChildren(
                  barSlot: barSlot,
                  minutesWidget: minutesWidget,
                  minutesWidth: effectiveMinutesWidth,
                ),
              ),
            ],
            if (hasSteps) ...[const SizedBox(height: 6), stepsWidget],
          ],
        );
    }

    return Semantics(
      key: Key('week-day-${day.wireDate}'),
      button: onTap != null,
      label: formatWeekDaySemanticsLabel(
        day,
        hasSessions: hasSessions,
        hasSteps: hasSteps,
      ),
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: display.isToday
            ? AppColors.surfaceContainerHighest
            : AppColors.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: display.isToday
              ? BorderSide(color: AppColors.tertiary.withValues(alpha: 0.7))
              : BorderSide.none,
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: rowContent,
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
    final count = parseStepsInput(_controller.text);
    if (count == null ||
        count < CardioLimits.stepsMin ||
        count > CardioLimits.stepsMax) {
      _focusNode.requestFocus();
      return;
    }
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
    final stepsTitle = formatStepsForDayLabel(widget.day, widget.today);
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          stepsTitle,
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
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_saveError != null) ...[
                        ErrorBanner(_saveError!, onRetry: _handleSave),
                        const SizedBox(height: 12),
                      ],
                      KineticButton(
                        text: 'Save',
                        variant: KineticButtonVariant.cardio,
                        isLoading: _isSaving,
                        onPressed: _handleSave,
                      ),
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
