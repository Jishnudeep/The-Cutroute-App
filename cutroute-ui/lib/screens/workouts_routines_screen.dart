import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/kinetic_bottom_nav.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_card.dart';
import '../core/widgets/kinetic_profile_avatar.dart';
import '../features/routines/routine_list_controller.dart';
import '../features/routines/routine_models.dart';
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
  final now = DateTime.now();
  final monthStr = '${now.year}-${now.month.toString().padLeft(2, '0')}';
  return await repo.calendar(monthStr);
});

class WorkoutsRoutinesScreen extends ConsumerWidget {
  const WorkoutsRoutinesScreen({super.key});

  void _showRoutinePreview(BuildContext context, Routine routine) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                routine.name,
                style: AppTypography.titleLarge.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (routine.notes != null) ...[
                const SizedBox(height: 8),
                Text(
                  routine.notes!,
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                'Exercises (${routine.exercises.length})',
                style: AppTypography.labelSmall.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              ...routine.exercises.map(
                (e) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(e.name, style: AppTypography.bodyMedium),
                      Text(
                        '${e.targetSets} sets',
                        style: AppTypography.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              KineticButton(
                text: 'Start workout',
                onPressed: () {
                  Navigator.of(context).pop();
                  context.push('/active-workout');
                },
              ),
            ],
          ),
        );
      },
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
            Text(
              'Workouts',
              style: AppTypography.displaySmall.copyWith(
                fontSize: 18,
                color: AppColors.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings, color: AppColors.primary),
            onPressed: () {},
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'My Routines',
                  style: AppTypography.displaySmall.copyWith(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => context.push('/routine/new'),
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
            const SizedBox(height: 16),
            routinesAsync.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (err, stack) {
                final message = err is ApiException
                    ? err.message
                    : 'Failed to fetch routines';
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
                  return _buildEmptyState(context);
                }
                return Column(
                  children: routines
                      .map((r) => _buildRoutineCard(r, context))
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
                  'Muscle Recovery State',
                  style: AppTypography.titleMedium.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'View recovery readiness by muscle group',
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

  Widget _buildEmptyState(BuildContext context) {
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
              onPressed: () => context.push('/routine/new'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryContainer,
                foregroundColor: Colors.white,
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
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoutineCard(Routine routine, BuildContext context) {
    return KineticCard(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      isInteractive: true,
      onTap: () => _showRoutinePreview(context, routine),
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
        final setCount = session.sets.length;
        final setLabel = setCount == 1
            ? '1 set logged'
            : '$setCount sets logged';
        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: KineticCard(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.primary, width: 1.5),
            ),
            isInteractive: true,
            onTap: () {
              try {
                context.push('/active-workout');
              } catch (_) {
                Navigator.of(context).pushNamed('/active-workout');
              }
            },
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
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    await ref
                        .read(workoutRepositoryProvider)
                        .discard(session.id);
                    ref.invalidate(activeWorkoutSessionProvider);
                  },
                  child: Text(
                    'Discard',
                    style: AppTypography.labelLarge.copyWith(
                      color: AppColors.error,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }

  Widget _buildCalendarSection(BuildContext context, WidgetRef ref) {
    final calendarAsync = ref.watch(workoutCalendarProvider);
    final now = DateTime.now();
    final monthName = _monthName(now.month);
    final year = now.year;
    final daysInMonth = DateTime(year, now.month + 1, 0).day;

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: KineticCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
            const SizedBox(height: 16),
            calendarAsync.when(
              data: (workoutDates) {
                final workoutDays = workoutDates
                    .where((d) => d.year == year && d.month == now.month)
                    .map((d) => d.day)
                    .toSet();

                return SizedBox(
                  height: 64,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: daysInMonth,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final day = index + 1;
                      final date = DateTime(year, now.month, day);
                      final isToday = day == now.day;
                      final hasWorkout = workoutDays.contains(day);
                      final weekdayName = _weekdayName(date.weekday);

                      return Container(
                        width: 44,
                        decoration: BoxDecoration(
                          color: isToday
                              ? AppColors.primaryContainer.withValues(
                                  alpha: 0.3,
                                )
                              : AppColors.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(12),
                          border: isToday
                              ? Border.all(color: AppColors.primary, width: 1.5)
                              : null,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              weekdayName,
                              style: AppTypography.labelSmall.copyWith(
                                fontSize: 10,
                                color: isToday
                                    ? AppColors.primary
                                    : AppColors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$day',
                              style: AppTypography.bodyMedium.copyWith(
                                fontWeight: isToday
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: isToday
                                    ? AppColors.primary
                                    : AppColors.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            if (hasWorkout)
                              Container(
                                width: 5,
                                height: 5,
                                decoration: const BoxDecoration(
                                  color: AppColors.primary,
                                  shape: BoxShape.circle,
                                ),
                              )
                            else
                              const SizedBox(height: 5),
                          ],
                        ),
                      );
                    },
                  ),
                );
              },
              loading: () => const SizedBox(height: 64),
              error: (_, _) => const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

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

  static String _weekdayName(int weekday) {
    const days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return days[weekday - 1];
  }
}
