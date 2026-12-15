import 'package:flutter/material.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/utils/pluralize.dart';
import '../features/workouts/active_workout_controller.dart';

class WorkoutOverviewSheet extends StatelessWidget {
  final List<ExerciseProgress> exercises;
  final int currentIndex;
  final ValueChanged<int> onSelectExercise;
  final VoidCallback? onAddExercise;

  const WorkoutOverviewSheet({
    super.key,
    required this.exercises,
    required this.currentIndex,
    required this.onSelectExercise,
    this.onAddExercise,
  });

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.surfaceContainer,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppColors.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text('Workout Overview', style: AppTypography.titleLarge),
                    if (onAddExercise != null)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: () {
                          Navigator.of(context).pop();
                          onAddExercise!();
                        },
                        icon: const Icon(Icons.add, size: 20),
                        label: const Text('Add exercise'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              // Own Material so the rows' ink shows over the sheet's
              // decorated background instead of being hidden by it.
              Flexible(
                child: Material(
                  type: MaterialType.transparency,
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: exercises.length,
                    separatorBuilder: (context, index) => const Divider(
                      color: AppColors.outlineVariant,
                      height: 1,
                    ),
                    itemBuilder: (context, index) {
                      final prog = exercises[index];
                      final isCurrent = index == currentIndex;
                      final isDone =
                          prog.logged.length >= prog.exercise.targetSets;

                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        onTap: () {
                          Navigator.of(context).pop();
                          onSelectExercise(index);
                        },
                        leading: CircleAvatar(
                          radius: 14,
                          backgroundColor: isDone
                              ? AppColors.primary
                              : isCurrent
                              ? AppColors.primary.withValues(alpha: 0.2)
                              : AppColors.surfaceContainerHighest,
                          child: isDone
                              ? const Icon(
                                  Icons.check,
                                  size: 16,
                                  color: AppColors.onPrimary,
                                )
                              : Text(
                                  '${index + 1}',
                                  style: AppTypography.labelSmall.copyWith(
                                    color: isCurrent
                                        ? AppColors.primary
                                        : AppColors.onSurfaceVariant,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                        title: Text(
                          prog.exercise.name,
                          style: AppTypography.bodyLarge.copyWith(
                            fontWeight: isCurrent
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isCurrent
                                ? AppColors.primary
                                : AppColors.onSurface,
                          ),
                        ),
                        subtitle: Text(
                          prog.exercise.muscleGroup.label,
                          style: AppTypography.labelSmall.copyWith(
                            color: AppColors.onSurfaceVariant,
                          ),
                        ),
                        trailing: Text(
                          '${prog.logged.length}/${pluralize(prog.exercise.targetSets, 'set')}',
                          style: AppTypography.metricSmall.copyWith(
                            fontSize: 14,
                            color: isDone
                                ? AppColors.primary
                                : AppColors.onSurfaceVariant,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
