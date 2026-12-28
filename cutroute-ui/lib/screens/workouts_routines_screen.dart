import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/utils/pluralize.dart';
import '../core/widgets/confirm_destructive.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_bottom_nav.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_card.dart';
import '../core/widgets/profile_initial_avatar.dart';
import '../features/profile/profile_repository.dart';
import '../features/routines/routine_editor_controller.dart';
import '../features/routines/routine_list_controller.dart';
import '../features/routines/routine_models.dart';
import '../features/routines/routine_repository.dart';
import '../features/routines/superset_logic.dart';
import '../features/today/today_logic.dart';
import '../features/workouts/active_workout_controller.dart';
import '../features/workouts/calendar_strip.dart';
import '../features/workouts/dropset_logic.dart';
import '../features/workouts/workout_day_picker.dart';
import '../features/workouts/workout_detail_providers.dart';
import '../features/workouts/workout_models.dart';
import '../features/workouts/workout_repository.dart';
import '../features/workouts/workout_start_flow.dart';

final activeWorkoutSessionProvider =
    FutureProvider.autoDispose<WorkoutSession?>((ref) async {
      final repo = ref.watch(workoutRepositoryProvider);
      return await repo.active();
    });

final workoutCalendarProvider = FutureProvider.autoDispose<List<DateTime>>((
  ref,
) async {
  final repo = ref.watch(workoutRepositoryProvider);
  final now = ref.read(workoutsClockProvider)();
  final monthStr = '${now.year}-${now.month.toString().padLeft(2, '0')}';
  return await repo.calendar(monthStr);
});

class WorkoutsRoutinesScreen extends ConsumerWidget {
  const WorkoutsRoutinesScreen({super.key});

  void _pushActiveWorkout(BuildContext context, WidgetRef ref) {
    unawaited(
      pushActiveWorkoutRoute(
        context,
        onReturned: () {
          ref.invalidate(activeWorkoutSessionProvider);
          ref.invalidate(workoutCalendarProvider);
        },
      ),
    );
  }

  /// Opens the editor on an empty draft, never on what someone left behind.
  void _openNewRoutine(BuildContext context, WidgetRef ref) {
    ref.read(routineEditorControllerProvider.notifier).startNew();
    context.push('/routine/new');
  }

  /// Opens the editor with [routine] loaded into the draft.
  void _openEditRoutine(BuildContext context, WidgetRef ref, Routine routine) {
    ref.read(routineEditorControllerProvider.notifier).loadForEdit(routine);
    context.push('/routine/${routine.id}');
  }

  void _showUnfinishedDialog(
    BuildContext context,
    WidgetRef ref,
    Routine newRoutine,
    WorkoutSession existingSession,
  ) {
    showUnfinishedWorkoutDialog(
      context,
      ref,
      newRoutine,
      existingSession,
      onPushActiveWorkout: () => _pushActiveWorkout(context, ref),
      onDiscardedAndStarted: () {
        if (context.mounted) {
          ref.invalidate(activeWorkoutSessionProvider);
        }
      },
    );
  }

  void _showRoutinePreview(
    BuildContext screenContext,
    WidgetRef ref,
    Routine routine,
  ) {
    showOrangeModalBottomSheet<void>(
      context: screenContext,
      isScrollControlled: true,
      builder: (_) => _RoutinePreviewSheet(
        routine: routine,
        onEdit: () {
          if (screenContext.mounted) {
            _openEditRoutine(screenContext, ref, routine);
          }
        },
        onNavigateToWorkout: () {
          if (screenContext.mounted) {
            _pushActiveWorkout(screenContext, ref);
          }
        },
        onConflict: (existingSession) {
          if (screenContext.mounted) {
            _showUnfinishedDialog(screenContext, ref, routine, existingSession);
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routinesAsync = ref.watch(routineListControllerProvider);
    final profileAsync = ref.watch(profileProvider);
    final initial = profileAvatarInitial(profileAsync.value);

    return Scaffold(
      appBar: AppBar(
        scrolledUnderElevation: 0,
        titleSpacing: 8,
        title: Row(
          children: [
            ProfileInitialAvatar(
              initial: initial,
              onTap: () => context.push('/profile'),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text('Workouts', style: OrangeTypography.screenTitle),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings, color: OrangeColors.textSecondary),
            tooltip: 'Profile and settings',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: () => context.push('/profile'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildResumeCard(context, ref),
            _buildCalendarSection(context, ref),
            _buildMuscleRecoveryShortcut(context),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    'My routines',
                    style: OrangeTypography.screenTitle.copyWith(fontSize: 22),
                  ),
                  // While there are no routines, the empty state has the button.
                  if (routinesAsync.value?.isNotEmpty ?? false)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        foregroundColor: OrangeColors.accent,
                      ),
                      onPressed: () => _openNewRoutine(context, ref),
                      icon: const Icon(Icons.add_circle, size: 20),
                      label: const Text('Add'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            routinesAsync.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(color: OrangeColors.accent),
                ),
              ),
              error: (err, stack) {
                debugPrint('Failed to load routines: $err');
                final message = userMessageFor(err);
                return KineticCard(
                  child: Column(
                    children: [
                      Text(
                        message,
                        style: OrangeTypography.bodyMuted.copyWith(
                          color: OrangeColors.error,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () => ref
                            .read(routineListControllerProvider.notifier)
                            .refresh(),
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                );
              },
              data: (routines) {
                if (routines.isEmpty) {
                  return _buildEmptyState(context, ref);
                }
                return Column(
                  children: routines
                      .map((r) => _buildRoutineCard(r, context, ref))
                      .toList(),
                );
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: const KineticBottomNav(currentIndex: 1),
    );
  }

  Widget _buildMuscleRecoveryShortcut(BuildContext context) {
    return KineticCard(
      padding: const EdgeInsets.all(16),
      isInteractive: true,
      onTap: () => context.push('/muscle-recovery'),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: OrangeColors.raised,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.healing_outlined,
              color: OrangeColors.accent,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Recovery', style: OrangeTypography.cardTitle),
                Text(
                  'See which muscles are rested',
                  style: OrangeTypography.cardSubtitle,
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: OrangeColors.textSecondary),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, WidgetRef ref) {
    return KineticCard(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: const BoxDecoration(
              color: OrangeColors.raised,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.fitness_center,
              color: OrangeColors.textSecondary,
              size: 32,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'No routines yet. Build your first program to start tracking.',
            textAlign: TextAlign.center,
            style: OrangeTypography.bodyMuted,
          ),
          const SizedBox(height: 28),
          KineticButton(
            text: 'Add new routine',
            onPressed: () => _openNewRoutine(context, ref),
          ),
        ],
      ),
    );
  }

  Widget _buildRoutineCard(
    Routine routine,
    BuildContext context,
    WidgetRef ref,
  ) {
    return KineticCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      isInteractive: true,
      onTap: () => _showRoutinePreview(context, ref, routine),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: OrangeColors.raised,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.fitness_center, color: OrangeColors.accent),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(routine.name, style: OrangeTypography.cardTitle),
                const SizedBox(height: 4),
                Text(
                  pluralize(routine.exercises.length, 'exercise'),
                  style: OrangeTypography.cardSubtitle,
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: OrangeColors.textSecondary),
        ],
      ),
    );
  }

  Widget _buildResumeCard(BuildContext context, WidgetRef ref) {
    final activeAsync = ref.watch(activeWorkoutSessionProvider);
    return activeAsync.when(
      data: (session) {
        if (session == null) return const SizedBox.shrink();
        return _ResumeCard(
          session: session,
          onNavigate: () => _pushActiveWorkout(context, ref),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (err, _) {
        debugPrint('Failed to load active session: $err');
        return Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: KineticCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    "Couldn't load. Try again",
                    style: OrangeTypography.bodyMuted.copyWith(
                      color: OrangeColors.error,
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => ref.invalidate(activeWorkoutSessionProvider),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCalendarSection(BuildContext context, WidgetRef ref) {
    return const _CalendarSection();
  }
}

class _CalendarSection extends ConsumerStatefulWidget {
  const _CalendarSection();

  @override
  ConsumerState<_CalendarSection> createState() => _CalendarSectionState();
}

class _CalendarSectionState extends ConsumerState<_CalendarSection> {
  int? _loadingDay;

  static String _monthName(int month) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return months[month - 1];
  }

  Future<void> _onDayTap(DateTime day) async {
    if (_loadingDay != null) return;
    setState(() => _loadingDay = day.day);
    try {
      await openWorkoutForDay(
        context: context,
        ref: ref,
        day: day,
        onLoaded: () {
          if (mounted) setState(() => _loadingDay = null);
        },
        onMissing: () {
          if (mounted) ref.invalidate(workoutCalendarProvider);
        },
        onRetry: () {
          if (mounted) unawaited(_onDayTap(day));
        },
      );
    } finally {
      if (mounted) {
        setState(() => _loadingDay = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final calendarAsync = ref.watch(workoutCalendarProvider);
    final now = ref.read(workoutsClockProvider)();
    final monthName = _monthName(now.month);
    final year = now.year;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: KineticCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text('$monthName $year', style: OrangeTypography.cardTitle),
                  Text(
                    'Today: ${now.day} $monthName',
                    style: OrangeTypography.cardSubtitle,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            calendarAsync.when(
              data: (workoutDates) {
                final workoutDays = workoutDates
                    .where((d) => d.year == year && d.month == now.month)
                    .map((d) => d.day)
                    .toSet();

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    WorkoutCalendarStrip(
                      today: now,
                      workoutDays: workoutDays,
                      loadingDay: _loadingDay,
                      onDayTap: _onDayTap,
                    ),
                    if (workoutDays.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Tap a marked day to see that workout.',
                        style: OrangeTypography.cardSubtitle,
                      ),
                    ],
                  ],
                );
              },
              loading: () => const SizedBox(height: 64),
              error: (err, _) {
                debugPrint('Failed to load workout calendar: $err');
                return Row(
                  children: [
                    Expanded(
                      child: Text(
                        "Couldn't load. Try again",
                        style: OrangeTypography.bodyMuted.copyWith(
                          color: OrangeColors.error,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () => ref.invalidate(workoutCalendarProvider),
                      child: const Text('Try again'),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _RoutinePreviewSheet extends ConsumerStatefulWidget {
  final Routine routine;
  final VoidCallback onEdit;
  final VoidCallback onNavigateToWorkout;
  final void Function(WorkoutSession) onConflict;

  const _RoutinePreviewSheet({
    required this.routine,
    required this.onEdit,
    required this.onNavigateToWorkout,
    required this.onConflict,
  });

  @override
  ConsumerState<_RoutinePreviewSheet> createState() =>
      _RoutinePreviewSheetState();
}

class _RoutinePreviewSheetState extends ConsumerState<_RoutinePreviewSheet> {
  bool _isStarting = false;
  bool _isDeleting = false;
  String? _deleteError;
  final _errorKey = GlobalKey();

  Future<void> _handleDelete() async {
    if (_isDeleting || _isStarting) return;
    final routine = widget.routine;
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete ${routine.name}?',
      message: 'Past workouts keep their history.',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _isDeleting = true;
      _deleteError = null;
    });
    try {
      await ref.read(routineRepositoryProvider).delete(routine.id);
      ref.invalidate(routineListControllerProvider);
      if (mounted) Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        ref.invalidate(routineListControllerProvider);
        if (mounted) Navigator.of(context).pop();
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          const SnackBar(content: Text('That routine was already deleted.')),
        );
        return;
      }
      _showDeleteError(e);
    } catch (e) {
      _showDeleteError(e);
    }
  }

  void _showDeleteError(Object e) {
    debugPrint('Delete routine failed: $e');
    if (!mounted) return;
    setState(() {
      _isDeleting = false;
      _deleteError = userMessageFor(e);
    });
    // The message sits below the exercises: bring it into view.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _errorKey.currentContext;
      if (target != null) Scrollable.ensureVisible(target);
    });
  }

  Future<void> _handleStart() async {
    if (_isStarting || _isDeleting) return;
    setState(() => _isStarting = true);

    final navigated = await startRoutineWithConflictCheck(
      ref: ref,
      routine: widget.routine,
      onReadyToNavigate: () {
        if (mounted) {
          Navigator.of(context).pop();
        }
        widget.onNavigateToWorkout();
      },
      onConflict: (existingSession) {
        if (!mounted) return;
        Navigator.of(context).pop();
        widget.onConflict(existingSession);
      },
    );

    if (mounted && !navigated) {
      setState(() => _isStarting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;
    final ordered = [...widget.routine.exercises]
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final normalizedGroups = normalizeSupersetGroups([
      for (final e in ordered) e.supersetGroup,
    ]);
    final labels = supersetLabels(normalizedGroups);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Everything but the primary button scrolls, so "Start workout"
              // stays reachable with many exercises or large text.
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        widget.routine.name,
                        style: OrangeTypography.screenTitle,
                      ),
                      if (widget.routine.notes != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          widget.routine.notes!,
                          style: OrangeTypography.bodyMuted,
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        'Exercises (${widget.routine.exercises.length})',
                        style: OrangeTypography.cardSubtitle.copyWith(
                          color: OrangeColors.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (var i = 0; i < ordered.length; i++)
                        Builder(
                          builder: (context) {
                            final e = ordered[i];
                            final label = labels[i];
                            final setsText = pluralize(e.targetSets, 'set');
                            if (label == null) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        e.name,
                                        style: OrangeTypography.body,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      setsText,
                                      style: OrangeTypography.cardSubtitle,
                                    ),
                                  ],
                                ),
                              );
                            }
                            final group = normalizedGroups[i];
                            final linkedToPrev =
                                i > 0 && normalizedGroups[i - 1] == group;
                            final linkedToNext =
                                i < ordered.length - 1 &&
                                normalizedGroups[i + 1] == group;
                            return Semantics(
                              container: true,
                              excludeSemantics: true,
                              label: 'superset $label, ${e.name}, $setsText',
                              child: Stack(
                                children: [
                                  Positioned(
                                    key: ValueKey(
                                      'preview-superset-bar-${e.id}',
                                    ),
                                    left: 0,
                                    top: linkedToPrev ? 0 : 4,
                                    bottom: linkedToNext ? 0 : 4,
                                    width: 4,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: OrangeColors.accent,
                                        borderRadius: BorderRadius.vertical(
                                          top: linkedToPrev
                                              ? Radius.zero
                                              : const Radius.circular(2),
                                          bottom: linkedToNext
                                              ? Radius.zero
                                              : const Radius.circular(2),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      left: 12,
                                      top: 4,
                                      bottom: 4,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          label,
                                          style: OrangeTypography.body.copyWith(
                                            color: OrangeColors.accent,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            e.name,
                                            style: OrangeTypography.body,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Text(
                                          setsText,
                                          style: OrangeTypography.cardSubtitle,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      if (_deleteError != null) ...[
                        const SizedBox(height: 12),
                        KeyedSubtree(
                          key: _errorKey,
                          child: ErrorBanner(_deleteError!),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        children: [
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              foregroundColor: OrangeColors.accent,
                            ),
                            onPressed: _isStarting || _isDeleting
                                ? null
                                : () {
                                    Navigator.of(context).pop();
                                    widget.onEdit();
                                  },
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('Edit'),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              foregroundColor: OrangeColors.error,
                            ),
                            onPressed: _isStarting || _isDeleting
                                ? null
                                : _handleDelete,
                            icon: _isDeleting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: OrangeColors.error,
                                    ),
                                  )
                                : const Icon(Icons.delete_outline, size: 18),
                            label: const Text('Delete routine'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              KineticButton(
                text: 'Start workout',
                isLoading: _isStarting,
                onPressed: _handleStart,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResumeCard extends ConsumerStatefulWidget {
  final WorkoutSession session;
  final VoidCallback onNavigate;

  const _ResumeCard({required this.session, required this.onNavigate});

  @override
  ConsumerState<_ResumeCard> createState() => _ResumeCardState();
}

class _ResumeCardState extends ConsumerState<_ResumeCard> {
  bool _isResuming = false;
  bool _isDiscarding = false;
  String? _discardError;

  Future<void> _confirmAndDiscard() async {
    if (_isDiscarding) return;
    final setCount = countMainSets(widget.session.sets);
    final logged = setCount == 0
        ? "You haven't logged any sets."
        : 'You have logged ${pluralize(setCount, 'set')}.';
    final confirmed = await confirmDestructive(
      context,
      title: 'Discard this workout?',
      message: "$logged This can't be undone.",
      confirmLabel: 'Discard workout',
    );
    if (!confirmed || !mounted) return;
    await _discard();
  }

  /// Deletes the workout. On failure the card stays, with the reason and a
  /// Try again that skips the question the person already answered.
  Future<void> _discard() async {
    if (_isDiscarding) return;
    final timer = ref.read(restTimerProvider);
    setState(() {
      _isDiscarding = true;
      _discardError = null;
    });
    try {
      await ref.read(workoutRepositoryProvider).discard(widget.session.id);
      timer.stop();
      ref.invalidate(activeWorkoutSessionProvider);
    } catch (e) {
      debugPrint('Discard workout failed: $e');
      if (mounted) {
        setState(() => _discardError = userMessageFor(e));
      }
    } finally {
      if (mounted) {
        setState(() => _isDiscarding = false);
      }
    }
  }

  Routine? _findMatching(List<Routine> routines) {
    final routineId = widget.session.routineId;
    if (routineId == null) return null;
    for (final r in routines) {
      if (r.id == routineId) return r;
    }
    return null;
  }

  Future<void> _handleTap() async {
    if (_isResuming) return;
    final routinesAsync = ref.read(routineListControllerProvider);
    final loaded = routinesAsync.value;
    if (loaded != null) {
      final matching = _findMatching(loaded);
      if (matching == null) return;
      unawaited(
        ref
            .read(activeWorkoutControllerProvider.notifier)
            .resume(matching, widget.session),
      );
      widget.onNavigate();
      return;
    }

    setState(() => _isResuming = true);
    try {
      final routines = await ref
          .read(routineListControllerProvider.future)
          .catchError((_) => ref.read(routineRepositoryProvider).list());
      if (!mounted) return;
      final matching = _findMatching(routines);
      if (matching == null) return;
      unawaited(
        ref
            .read(activeWorkoutControllerProvider.notifier)
            .resume(matching, widget.session),
      );
      widget.onNavigate();
    } catch (_) {
      // Routine list error state surfaces the Retry action on this card.
    } finally {
      if (mounted) {
        setState(() => _isResuming = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final routinesAsync = ref.watch(routineListControllerProvider);
    final setCount = countMainSets(widget.session.sets);
    final setLabel = '${pluralize(setCount, 'set')} logged';
    final routines = routinesAsync.value;
    final routinesFailed = routinesAsync.hasError;
    final matchingRoutine = routines != null ? _findMatching(routines) : null;
    final routineMissing =
        !routinesFailed &&
        routines != null &&
        (widget.session.routineId == null || matchingRoutine == null);
    final canTap = !routineMissing && !routinesFailed;

    final Widget card;
    if (canTap) {
      card = Material(
        color: OrangeColors.accent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _handleTap,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: OrangeColors.onAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    color: OrangeColors.onAccent,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Resume workout',
                        style: OrangeTypography.screenTitle.copyWith(
                          color: OrangeColors.onAccent,
                          fontSize: 22,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(setLabel, style: OrangeTypography.heroBody),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      card = KineticCard(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: OrangeColors.raised,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: OrangeColors.textSecondary,
                size: 28,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Resume workout',
                    style: OrangeTypography.screenTitle.copyWith(fontSize: 22),
                  ),
                  const SizedBox(height: 4),
                  Text(setLabel, style: OrangeTypography.cardSubtitle),
                  if (routinesFailed) ...[
                    const SizedBox(height: 6),
                    Text(
                      "Couldn't load your routines. Try again",
                      style: OrangeTypography.cardSubtitle.copyWith(
                        color: OrangeColors.error,
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: EdgeInsets.zero,
                        alignment: Alignment.centerLeft,
                      ),
                      onPressed: () => ref
                          .read(routineListControllerProvider.notifier)
                          .refresh(),
                      child: const Text('Try again'),
                    ),
                  ] else if (routineMissing) ...[
                    const SizedBox(height: 6),
                    Text(
                      "This workout's routine was deleted. You can discard it.",
                      style: OrangeTypography.cardSubtitle.copyWith(
                        color: OrangeColors.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Discard sits outside the tappable card, in its own row, so a tap meant
    // to resume a workout can never land on it.
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          card,
          if (_discardError != null) ...[
            const SizedBox(height: 8),
            ErrorBanner(_discardError!, onRetry: _discard),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: _isDiscarding
                    ? OrangeColors.textSecondary
                    : OrangeColors.error,
              ),
              onPressed: _isDiscarding ? null : _confirmAndDiscard,
              child: const Text('Discard'),
            ),
          ),
        ],
      ),
    );
  }
}
