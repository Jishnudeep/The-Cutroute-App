import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/orange_theme.dart';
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

/// Shared unfinished-workout conflict dialog used by Today, Workouts and
/// Recovery.
void showUnfinishedWorkoutDialog(
  BuildContext context,
  WidgetRef ref,
  Routine newRoutine,
  WorkoutSession existingSession, {
  required VoidCallback onPushActiveWorkout,
  required VoidCallback onDiscardedAndStarted,
}) {
  showOrangeDialog<void>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        backgroundColor: OrangeColors.card,
        scrollable: true,
        content: Text(
          'You have an unfinished workout. Resume it, or discard it and start ${newRoutine.name}?',
          style: OrangeTypography.body,
        ),
        actionsOverflowDirection: VerticalDirection.down,
        actionsOverflowButtonSpacing: 8,
        actions: [
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: OrangeColors.textSecondary,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: OrangeColors.error,
              foregroundBuilder: roomForWrappedLabel,
            ),
            onPressed: () {
              ref.read(restTimerProvider).stop();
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
              backgroundColor: OrangeColors.accent,
              foregroundColor: OrangeColors.onAccent,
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
    },
  );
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
