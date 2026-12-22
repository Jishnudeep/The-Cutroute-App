import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/colors.dart';
import '../core/utils/pluralize.dart';
import '../core/theme/typography.dart';
import '../core/widgets/confirm_destructive.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_bottom_nav.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_card.dart';
import '../core/widgets/kinetic_profile_avatar.dart';
import '../features/routines/routine_editor_controller.dart';
import '../features/routines/routine_list_controller.dart';
import '../features/routines/routine_models.dart';
import '../features/routines/routine_repository.dart';
import '../features/workouts/active_workout_controller.dart';
import '../features/workouts/calendar_strip.dart';
import '../features/workouts/workout_detail_logic.dart';
import '../features/workouts/workout_detail_providers.dart';
import '../features/workouts/workout_models.dart';
import '../features/workouts/workout_repository.dart';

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
    final router = GoRouter.maybeOf(context);
    final Future<Object?> navFuture = router != null
        ? router.push('/active-workout')
        : Navigator.of(context).pushNamed('/active-workout');
    navFuture.then((_) {
      if (context.mounted) {
        ref.invalidate(activeWorkoutSessionProvider);
        ref.invalidate(workoutCalendarProvider);
      }
    });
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

  Routine? _findRoutineById(WidgetRef ref, String? routineId) {
    if (routineId == null) return null;
    final routines = ref.read(routineListControllerProvider).value;
    if (routines == null) return null;
    for (final r in routines) {
      if (r.id == routineId) return r;
    }
    return null;
  }

  void _showUnfinishedWorkoutDialog(
    BuildContext context,
    WidgetRef ref,
    Routine newRoutine,
    WorkoutSession existingSession,
  ) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.surfaceContainer,
          content: Text(
            'You have an unfinished workout. Resume it, or discard it and start ${newRoutine.name}?',
            style: AppTypography.bodyMedium.copyWith(
              color: AppColors.onSurface,
            ),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 48),
                foregroundColor: AppColors.error,
              ),
              onPressed: () {
                Navigator.of(dialogContext).pop();
                unawaited(
                  ref
                      .read(activeWorkoutControllerProvider.notifier)
                      .discardAndStart(existingSession.id, newRoutine)
                      .then((_) {
                        if (context.mounted) {
                          ref.invalidate(activeWorkoutSessionProvider);
                        }
                      }),
                );
                _pushActiveWorkout(context, ref);
              },
              child: const Text('Discard and start new'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(0, 48),
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
              ),
              onPressed: () {
                Navigator.of(dialogContext).pop();
                final existingRoutine = _findRoutineById(
                  ref,
                  existingSession.routineId,
                );
                if (existingRoutine == null) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          "This workout's routine was deleted. You can discard it.",
                        ),
                      ),
                    );
                  }
                  return;
                }
                unawaited(
                  ref
                      .read(activeWorkoutControllerProvider.notifier)
                      .resume(existingRoutine, existingSession),
                );
                _pushActiveWorkout(context, ref);
              },
              child: const Text('Resume'),
            ),
          ],
        );
      },
    );
  }

  void _showRoutinePreview(
    BuildContext screenContext,
    WidgetRef ref,
    Routine routine,
  ) {
    showModalBottomSheet<void>(
      context: screenContext,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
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
            _showUnfinishedWorkoutDialog(
              screenContext,
              ref,
              routine,
              existingSession,
            );
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routinesAsync = ref.watch(routineListControllerProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceContainerLow,
        scrolledUnderElevation: 0,
        elevation: 0,
        title: Row(
          children: [
            const KineticProfileAvatar(
              imageUrl:
                  'https://lh3.googleusercontent.com/aida-public/AB6AXuAzt3VOrq7dd0iH3W7SsewN3YXTeXbTSsrKRDtxFROOoZA_n7Myr5Ch7qlMgF5NNMcWuMl7kf97tUd14BSy7vV-FDjh5l7WRDZT1J_P_RPYwQRBbU_3Yv1OOKuZ9k7u3WvwnXatUZc5O3uT8CDrPnk7rFajRmL57xb4Ac_Zx6_QI7qDf7BMyT5jrd6OsxgcdlGYtaFzpejzXwLYyzHcIruBapZsGebEbD4MFC9mL6o8uWP64K0xgW7qAldw6dnUYVWISGhODvMZfs8',
              size: 32,
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                'Workouts',
                style: AppTypography.displaySmall.copyWith(
                  fontSize: 18,
                  color: AppColors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings, color: AppColors.primary),
            tooltip: 'Profile and settings',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: () => context.push('/profile'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
          bottom: 120,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildResumeCard(context, ref),
            _buildCalendarSection(context, ref),
            _buildMuscleRecoveryShortcut(context),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    'My Routines',
                    style: AppTypography.displaySmall.copyWith(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  // While there are no routines, the empty state has the button.
                  if (routinesAsync.value?.isNotEmpty ?? false)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () => _openNewRoutine(context, ref),
                      icon: const Icon(
                        Icons.add_circle,
                        size: 20,
                        color: AppColors.primary,
                      ),
                      label: Text(
                        'Add',
                        style: AppTypography.labelLarge.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            routinesAsync.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (err, stack) {
                debugPrint('Failed to load routines: $err');
                final message = userMessageFor(err);
                return KineticCard(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Text(
                          message,
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppColors.error,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.black,
                          ),
                          onPressed: () => ref
                              .read(routineListControllerProvider.notifier)
                              .refresh(),
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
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
      extendBody: true,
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
              color: AppColors.secondary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.healing_outlined,
              color: AppColors.secondary,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Recovery estimate',
                  style: AppTypography.titleMedium.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'See which muscles are rested',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.onSurfaceVariant),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, WidgetRef ref) {
    return KineticCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 32),
        child: Column(
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: const BoxDecoration(
                color: AppColors.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.fitness_center,
                color: AppColors.onSurfaceVariant,
                size: 32,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'No routines yet. Build your first program to start tracking.',
              textAlign: TextAlign.center,
              style: AppTypography.bodyLarge.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () => _openNewRoutine(context, ref),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryContainer,
                foregroundColor: AppColors.onGradient,
                minimumSize: const Size(double.infinity, 56),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 0,
              ),
              child: Text(
                'Add New Routine',
                style: AppTypography.displaySmall.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.onGradient,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoutineCard(
    Routine routine,
    BuildContext context,
    WidgetRef ref,
  ) {
    return KineticCard(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      isInteractive: true,
      onTap: () => _showRoutinePreview(context, ref, routine),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.fitness_center, color: AppColors.primary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  routine.name,
                  style: AppTypography.titleLarge.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${routine.exercises.length} Exercises',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.onSurfaceVariant),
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
          padding: const EdgeInsets.only(bottom: 24),
          child: KineticCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    "Couldn't load. Try again",
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.error,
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
    final messenger = ScaffoldMessenger.of(context);
    try {
      final history = await ref
          .read(workoutRepositoryProvider)
          .history(days: 62);
      if (!mounted) return;
      final sessions = completedSessionsForDay(history, day);
      if (sessions.isEmpty) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          const SnackBar(content: Text('That workout is no longer here.')),
        );
        ref.invalidate(workoutCalendarProvider);
        return;
      }
      if (sessions.length == 1) {
        context.push('/workout/${sessions.single.id}');
        return;
      }
      setState(() => _loadingDay = null);
      await _showSessionPicker(sessions);
    } catch (e) {
      debugPrint('Failed to open calendar day: $e');
      if (!mounted) return;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: const Text("Couldn't open that day. Check your connection."),
          action: SnackBarAction(
            label: 'Try again',
            onPressed: () {
              if (mounted) {
                unawaited(_onDayTap(day));
              }
            },
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _loadingDay = null);
      }
    }
  }

  Future<void> _showSessionPicker(List<WorkoutSession> sessions) async {
    final chosenId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Which workout?',
                    style: AppTypography.titleLarge,
                  ),
                ),
                const SizedBox(height: 12),
                for (final s in sessions) ...[
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.of(sheetCtx).pop(s.id),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 56),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (s.routineName != null &&
                                              s.routineName!.trim().isNotEmpty)
                                          ? s.routineName!.trim()
                                          : 'Workout',
                                      style: AppTypography.titleMedium,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      s.durationMinutes != null
                                          ? '${formatClockTime(s.startTime.toLocal())}, ${s.durationMinutes} min'
                                          : formatClockTime(
                                              s.startTime.toLocal(),
                                            ),
                                      style: AppTypography.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right,
                                color: AppColors.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
    if (chosenId != null && mounted) {
      context.push('/workout/$chosenId');
    }
  }

  @override
  Widget build(BuildContext context) {
    final calendarAsync = ref.watch(workoutCalendarProvider);
    final now = ref.read(workoutsClockProvider)();
    final monthName = _monthName(now.month);
    final year = now.year;

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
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
                  Text(
                    '$monthName $year',
                    style: AppTypography.titleMedium.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'Today: ${now.day} $monthName',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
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
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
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
                        style: AppTypography.bodyMedium.copyWith(
                          color: AppColors.error,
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

    var navigated = false;
    final result = await ref
        .read(activeWorkoutControllerProvider.notifier)
        .start(
          widget.routine,
          onReadyToNavigate: () {
            navigated = true;
            if (mounted) {
              Navigator.of(context).pop();
            }
            widget.onNavigateToWorkout();
          },
        );

    if (!mounted) return;
    if (result.hasConflict && !navigated) {
      Navigator.of(context).pop();
      widget.onConflict(result.conflictingSession!);
    } else if (!navigated) {
      setState(() => _isStarting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;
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
                        style: AppTypography.titleLarge.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (widget.routine.notes != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          widget.routine.notes!,
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        'Exercises (${widget.routine.exercises.length})',
                        style: AppTypography.labelSmall.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final e in widget.routine.exercises)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  e.name,
                                  style: AppTypography.bodyMedium,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                pluralize(e.targetSets, 'set'),
                                style: AppTypography.bodySmall,
                              ),
                            ],
                          ),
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
                              foregroundColor: AppColors.error,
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
    final setCount = widget.session.sets.length;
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
    setState(() {
      _isDiscarding = true;
      _discardError = null;
    });
    try {
      await ref.read(workoutRepositoryProvider).discard(widget.session.id);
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
    final setCount = widget.session.sets.length;
    final setLabel = '${pluralize(setCount, 'set')} logged';
    final routines = routinesAsync.value;
    final routinesFailed = routinesAsync.hasError;
    final matchingRoutine = routines != null ? _findMatching(routines) : null;
    final routineMissing =
        !routinesFailed &&
        routines != null &&
        (widget.session.routineId == null || matchingRoutine == null);
    final canTap = !routineMissing && !routinesFailed;

    // Discard sits outside the tappable card, in its own row, so a tap meant
    // to resume a workout can never land on it.
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KineticCard(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.primary, width: 1.5),
            ),
            isInteractive: canTap,
            onTap: canTap ? _handleTap : null,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    color: AppColors.primary,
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
                        style: AppTypography.titleLarge.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        setLabel,
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                      if (routinesFailed) ...[
                        const SizedBox(height: 4),
                        Text(
                          "Couldn't load your routines. Try again",
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.error,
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
                        const SizedBox(height: 4),
                        Text(
                          "This workout's routine was deleted. You can discard it.",
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_discardError != null) ...[
            const SizedBox(height: 8),
            ErrorBanner(_discardError!, onRetry: _discard),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: _isDiscarding ? null : _confirmAndDiscard,
              child: Text(
                'Discard',
                style: AppTypography.labelLarge.copyWith(
                  color: _isDiscarding
                      ? AppColors.onSurfaceVariant
                      : AppColors.error,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
