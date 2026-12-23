import 'package:flutter/material.dart';
import '../core/theme/orange_theme.dart';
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
          color: OrangeColors.card,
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
                    color: OrangeColors.outline,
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
                        'Workout overview',
                        style: OrangeTypography.screenTitle.copyWith(
                          fontSize: 22,
                        ),
                      ),
                    ),
                    if (onAddExercise != null)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          foregroundColor: OrangeColors.accent,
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
                        const Divider(color: OrangeColors.divider, height: 1),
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
                          backgroundColor: isCurrent
                              ? OrangeColors.text
                              : OrangeColors.raised,
                          child: isDone && !isCurrent
                              ? const Icon(
                                  Icons.check,
                                  size: 16,
                                  color: OrangeColors.textSecondary,
                                )
                              : Text(
                                  '${index + 1}',
                                  style: OrangeTypography.chartAxis.copyWith(
                                    color: isCurrent
                                        ? OrangeColors.onAccent
                                        : OrangeColors.textSecondary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                        title: Text(
                          prog.exercise.name,
                          style: OrangeTypography.body.copyWith(
                            fontWeight: isCurrent
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: OrangeColors.text,
                          ),
                        ),
                        subtitle: Text(
                          prog.exercise.muscleGroup.label,
                          style: OrangeTypography.cardSubtitle,
                        ),
                        trailing: Text(
                          '${prog.logged.length}/${pluralize(prog.exercise.targetSets, 'set')}',
                          style: OrangeTypography.rowValue.copyWith(
                            fontSize: 14,
                            color: isDone
                                ? OrangeColors.accent
                                : OrangeColors.textSecondary,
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
