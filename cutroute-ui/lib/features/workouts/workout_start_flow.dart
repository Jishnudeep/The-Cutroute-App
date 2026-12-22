import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/colors.dart';
import '../../core/theme/orange_theme.dart';
import '../../core/theme/typography.dart';
import '../routines/routine_list_controller.dart';
import '../routines/routine_models.dart';
import 'active_workout_controller.dart';
import 'workout_models.dart';

/// Finds a routine by [routineId] in the loaded routine list, or null.
Routine? findLoadedRoutineById(WidgetRef ref, String? routineId) {
  if (routineId == null) return null;
  final routines = ref.read(routineListControllerProvider).value;
  if (routines == null) return null;
  for (final r in routines) {
    if (r.id == routineId) return r;
  }
  return null;
}

/// Shared unfinished-workout conflict dialog used by both Workouts and
/// Recovery. When [orangeTheme] is true, renders in the orange palette.
void showUnfinishedWorkoutDialog(
  BuildContext context,
  WidgetRef ref,
  Routine newRoutine,
  WorkoutSession existingSession, {
  required VoidCallback onPushActiveWorkout,
  required VoidCallback onDiscardedAndStarted,
  bool orangeTheme = false,
}) {
  final bg = orangeTheme ? OrangeColors.card : AppColors.surfaceContainer;
  final bodyStyle = orangeTheme
      ? OrangeTypography.body
      : AppTypography.bodyMedium.copyWith(color: AppColors.onSurface);
  final cancelColor = orangeTheme
      ? OrangeColors.textSecondary
      : AppColors.primary;
  final errorColor = orangeTheme ? OrangeColors.error : AppColors.error;
  final primaryBg = orangeTheme ? OrangeColors.accent : AppColors.primary;
  final primaryFg = orangeTheme ? OrangeColors.onAccent : AppColors.onPrimary;

  Widget buildDialog(BuildContext dialogContext) {
    return AlertDialog(
      backgroundColor: bg,
      scrollable: true,
      content: Text(
        'You have an unfinished workout. Resume it, or discard it and start ${newRoutine.name}?',
        style: bodyStyle,
      ),
      actionsOverflowDirection: VerticalDirection.down,
      actionsOverflowButtonSpacing: 8,
      actions: [
        TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            foregroundColor: cancelColor,
          ),
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            foregroundColor: errorColor,
          ),
          onPressed: () {
            Navigator.of(dialogContext).pop();
            unawaited(
              ref
                  .read(activeWorkoutControllerProvider.notifier)
                  .discardAndStart(existingSession.id, newRoutine)
                  .then((_) {
                    onDiscardedAndStarted();
                  }),
            );
            onPushActiveWorkout();
          },
          child: const Text('Discard and start new'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor: primaryBg,
            foregroundColor: primaryFg,
            elevation: 0,
          ),
          onPressed: () {
            Navigator.of(dialogContext).pop();
            final existingRoutine = findLoadedRoutineById(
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
            onPushActiveWorkout();
          },
          child: const Text('Resume'),
        ),
      ],
    );
  }

  if (orangeTheme) {
    showOrangeDialog<void>(context: context, builder: buildDialog);
  } else {
    showDialog<void>(context: context, builder: buildDialog);
  }
}

/// Starts [routine] via [ActiveWorkoutController], navigating when ready or
/// calling [onConflict] when another workout is already in progress.
Future<bool> startRoutineWithConflictCheck({
  required WidgetRef ref,
  required Routine routine,
  required VoidCallback onReadyToNavigate,
  required void Function(WorkoutSession existingSession) onConflict,
}) async {
  var navigated = false;
  final result = await ref
      .read(activeWorkoutControllerProvider.notifier)
      .start(
        routine,
        onReadyToNavigate: () {
          navigated = true;
          onReadyToNavigate();
        },
      );
  if (result.hasConflict && !navigated) {
    onConflict(result.conflictingSession!);
    return false;
  }
  return navigated;
}

/// Pushes `/active-workout` and runs [onReturned] once popped.
Future<void> pushActiveWorkoutRoute(
  BuildContext context, {
  required VoidCallback onReturned,
}) async {
  final router = GoRouter.maybeOf(context);
  final Future<Object?> navFuture = router != null
      ? router.push('/active-workout')
      : Navigator.of(context).pushNamed('/active-workout');
  await navFuture;
  if (context.mounted) {
    onReturned();
  }
}
