import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/colors.dart';
import '../../core/theme/orange_theme.dart';
import '../../core/theme/typography.dart';
import 'workout_detail_logic.dart';
import 'workout_models.dart';
import 'workout_repository.dart';

/// Opens a bottom sheet letting the user pick one workout when a day has two
/// or more completed sessions.
Future<String?> showWorkoutSessionPicker(
  BuildContext context,
  List<WorkoutSession> sessions, {
  bool useOrangeTheme = false,
}) {
  Widget buildSheet(BuildContext sheetCtx) {
    final titleStyle = useOrangeTheme
        ? OrangeTypography.cardTitle.copyWith(fontSize: 18)
        : AppTypography.titleLarge;
    final rowTitleStyle = useOrangeTheme
        ? OrangeTypography.rowTitle
        : AppTypography.titleMedium;
    final rowSubtitleStyle = useOrangeTheme
        ? OrangeTypography.rowSubtitle
        : AppTypography.bodySmall;
    final chevronColor = useOrangeTheme
        ? OrangeColors.textSecondary
        : AppColors.onSurfaceVariant;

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
              child: Text('Which workout?', style: titleStyle),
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
                                  style: rowTitleStyle,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  s.durationMinutes != null
                                      ? '${formatClockTime(s.startTime.toLocal())}, ${s.durationMinutes} min'
                                      : formatClockTime(s.startTime.toLocal()),
                                  style: rowSubtitleStyle,
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right, color: chevronColor),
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
  }

  if (useOrangeTheme) {
    return showOrangeModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: buildSheet,
    );
  }

  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surfaceContainerHigh,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: buildSheet,
  );
}

/// Fetches the sessions for [day] (by [month] when supplied, else recent
/// `days: 62`), opens `/workout/:id` directly for a single session, or shows
/// the picker sheet when two or more completed sessions occurred that day.
Future<void> openWorkoutForDay({
  required BuildContext context,
  required WidgetRef ref,
  required DateTime day,
  String? month,
  bool useOrangeTheme = false,
  VoidCallback? onLoaded,
  VoidCallback? onMissing,
  Future<void> Function(String workoutId)? onOpenWorkout,
  VoidCallback? onRetry,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final router = GoRouter.maybeOf(context);
  try {
    final repo = ref.read(workoutRepositoryProvider);
    final history = month != null
        ? await repo.history(month: month)
        : await repo.history(days: 62);
    if (!context.mounted) return;
    final sessions = completedSessionsForDay(history, day);
    if (sessions.isEmpty) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        const SnackBar(content: Text('That workout is no longer here.')),
      );
      onMissing?.call();
      return;
    }

    final String? chosenId;
    if (sessions.length == 1) {
      chosenId = sessions.single.id;
    } else {
      onLoaded?.call();
      chosenId = await showWorkoutSessionPicker(
        context,
        sessions,
        useOrangeTheme: useOrangeTheme,
      );
    }
    if (chosenId == null || !context.mounted) return;

    if (onOpenWorkout != null) {
      await onOpenWorkout(chosenId);
    } else if (router != null) {
      await router.push('/workout/$chosenId');
    }
  } catch (e) {
    debugPrint('Failed to open calendar day: $e');
    if (!context.mounted) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: const Text("Couldn't open that day. Check your connection."),
        action: onRetry == null
            ? null
            : SnackBarAction(
                label: 'Try again',
                onPressed: () {
                  if (context.mounted) {
                    onRetry();
                  }
                },
              ),
      ),
    );
  }
}
