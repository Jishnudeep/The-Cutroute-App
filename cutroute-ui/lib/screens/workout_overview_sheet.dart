import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/theme/orange_theme.dart';
import '../core/utils/pluralize.dart';
import '../features/routines/superset_logic.dart';
import '../features/workouts/active_workout_controller.dart';
import '../features/workouts/dropset_logic.dart';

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
    final groups = normalizeSupersetGroups([
      for (final e in exercises) e.exercise.supersetGroup,
    ]);
    final labels = supersetLabels([
      for (final e in exercises) e.exercise.supersetGroup,
    ]);
    final hasSuperset = labels.any((l) => l != null);
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);
    final badgeStyle = OrangeTypography.chartAxis.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.bold,
    );
    var leadingSlotWidth = hasSuperset ? 32.0 : 28.0;
    for (var i = 0; i < exercises.length; i++) {
      final isRowLinked = groups[i] != null;
      final text = labels[i] ?? '${i + 1}';
      final painter = TextPainter(
        text: TextSpan(text: text, style: badgeStyle),
        textDirection: textDirection,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      final minForRow = isRowLinked ? 32.0 : 28.0;
      final pad = isRowLinked ? 12.0 : 8.0;
      final width = math.max(minForRow, painter.width + pad);
      painter.dispose();
      if (width > leadingSlotWidth) leadingSlotWidth = width;
    }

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
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: exercises.length,
                    itemBuilder: (context, index) {
                      final prog = exercises[index];
                      final isCurrent = index == currentIndex;
                      final mainDone = countMainSets(prog.logged);
                      final isDone = mainDone >= prog.exercise.targetSets;
                      final label = labels[index];
                      final group = groups[index];
                      final isLinked = group != null;
                      final linkedToPrev =
                          isLinked && index > 0 && groups[index - 1] == group;
                      final linkedToNext =
                          isLinked &&
                          index < exercises.length - 1 &&
                          groups[index + 1] == group;

                      final subtitleText = isLinked
                          ? 'Superset · ${prog.exercise.muscleGroup.label}'
                          : prog.exercise.muscleGroup.label;
                      final spokenLabel = isLinked
                          ? '${prog.exercise.name}, superset $label, '
                                '${prog.exercise.muscleGroup.label}, '
                                '$mainDone of ${pluralize(prog.exercise.targetSets, 'set')} done'
                                '${isCurrent ? ', current' : ''}'
                          : '${prog.exercise.name}, '
                                '${prog.exercise.muscleGroup.label}, '
                                '$mainDone of ${pluralize(prog.exercise.targetSets, 'set')} done'
                                '${isCurrent ? ', current' : ''}';

                      final tile = Semantics(
                        button: true,
                        selected: isCurrent,
                        excludeSemantics: true,
                        label: spokenLabel,
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          onTap: () {
                            Navigator.of(context).pop();
                            onSelectExercise(index);
                          },
                          leading: SizedBox(
                            width: leadingSlotWidth,
                            child: Center(
                              widthFactor: 1.0,
                              heightFactor: 1.0,
                              child: Container(
                                constraints: BoxConstraints(
                                  minWidth: isLinked ? 32 : 28,
                                  minHeight: isLinked ? 32 : 28,
                                ),
                                padding: isLinked
                                    ? const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 4,
                                      )
                                    : const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(100),
                                  color: isCurrent
                                      ? OrangeColors.text
                                      : OrangeColors.raised,
                                ),
                                child: Center(
                                  widthFactor: 1.0,
                                  heightFactor: 1.0,
                                  child: !isLinked && isDone && !isCurrent
                                      ? const Icon(
                                          Icons.check,
                                          size: 16,
                                          color: OrangeColors.textSecondary,
                                        )
                                      : Text(
                                          isLinked ? label! : '${index + 1}',
                                          style: badgeStyle.copyWith(
                                            color: isCurrent
                                                ? OrangeColors.onAccent
                                                : OrangeColors.textSecondary,
                                          ),
                                        ),
                                ),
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
                            subtitleText,
                            style: OrangeTypography.cardSubtitle,
                          ),
                          trailing: Text(
                            '$mainDone/${pluralize(prog.exercise.targetSets, 'set')}',
                            style: OrangeTypography.rowValue.copyWith(
                              fontSize: 14,
                              color: isDone
                                  ? OrangeColors.accent
                                  : OrangeColors.textSecondary,
                            ),
                          ),
                        ),
                      );

                      final rowContent = Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          tile,
                          if (index < exercises.length - 1)
                            const Divider(
                              color: OrangeColors.divider,
                              height: 1,
                            ),
                        ],
                      );

                      if (!hasSuperset) return rowContent;

                      return Stack(
                        children: [
                          if (isLinked)
                            Positioned(
                              key: Key('superset-overview-bar-$index'),
                              left: 0,
                              top: 0,
                              bottom: 0,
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
                            padding: const EdgeInsets.only(left: 14),
                            child: rowContent,
                          ),
                        ],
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
