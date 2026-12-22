import 'package:flutter/material.dart';
import '../core/theme/colors.dart';
import '../core/theme/orange_theme.dart';
import '../core/theme/typography.dart';
import '../core/utils/pluralize.dart';
import '../features/workouts/active_workout_controller.dart';

class WorkoutOverviewSheet extends StatelessWidget {
  final List<ExerciseProgress> exercises;
  final int currentIndex;
  final ValueChanged<int> onSelectExercise;
  final VoidCallback? onAddExercise;
  final bool orangeTheme;

  const WorkoutOverviewSheet({
    super.key,
    required this.exercises,
    required this.currentIndex,
    required this.onSelectExercise,
    this.onAddExercise,
    this.orangeTheme = false,
  });

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;
    final bg = orangeTheme ? OrangeColors.card : AppColors.surfaceContainer;
    final handleColor = orangeTheme
        ? OrangeColors.outline
        : AppColors.outlineVariant;
    final dividerColor = orangeTheme
        ? OrangeColors.divider
        : AppColors.outlineVariant;
    final accent = orangeTheme ? OrangeColors.accent : AppColors.primary;
    final onAccent = orangeTheme ? OrangeColors.onAccent : AppColors.onPrimary;
    final primaryText = orangeTheme ? OrangeColors.text : AppColors.onSurface;
    final secondaryText = orangeTheme
        ? OrangeColors.textSecondary
        : AppColors.onSurfaceVariant;
    final raised = orangeTheme
        ? OrangeColors.raised
        : AppColors.surfaceContainerHighest;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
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
                    color: handleColor,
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
                    Semantics(
                      header: true,
                      child: Text(
                        'Workout Overview',
                        style: orangeTheme
                            ? OrangeTypography.screenTitle.copyWith(
                                fontSize: 22,
                              )
                            : AppTypography.titleLarge,
                      ),
                    ),
                    if (onAddExercise != null)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          foregroundColor: accent,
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
                    separatorBuilder: (context, index) =>
                        Divider(color: dividerColor, height: 1),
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
                          backgroundColor: isCurrent && orangeTheme
                              ? OrangeColors.text
                              : isDone
                              ? (orangeTheme ? OrangeColors.raised : accent)
                              : isCurrent
                              ? accent.withValues(alpha: 0.2)
                              : raised,
                          child: isDone && !(isCurrent && orangeTheme)
                              ? Icon(
                                  Icons.check,
                                  size: 16,
                                  color: orangeTheme
                                      ? OrangeColors.textSecondary
                                      : onAccent,
                                )
                              : Text(
                                  '${index + 1}',
                                  style: AppTypography.labelSmall.copyWith(
                                    color: isCurrent
                                        ? (orangeTheme
                                              ? OrangeColors.onAccent
                                              : accent)
                                        : secondaryText,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                        title: Text(
                          prog.exercise.name,
                          style:
                              (orangeTheme
                                      ? OrangeTypography.body
                                      : AppTypography.bodyLarge)
                                  .copyWith(
                                    fontWeight: isCurrent
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                    color: isCurrent
                                        ? (orangeTheme
                                              ? OrangeColors.text
                                              : accent)
                                        : primaryText,
                                  ),
                        ),
                        subtitle: Text(
                          prog.exercise.muscleGroup.label,
                          style:
                              (orangeTheme
                                      ? OrangeTypography.cardSubtitle
                                      : AppTypography.labelSmall)
                                  .copyWith(color: secondaryText),
                        ),
                        trailing: Text(
                          '${prog.logged.length}/${pluralize(prog.exercise.targetSets, 'set')}',
                          style: AppTypography.metricSmall.copyWith(
                            fontSize: 14,
                            color: isDone ? accent : secondaryText,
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
