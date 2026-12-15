import 'package:flutter/material.dart';
import '../theme/colors.dart';
import '../theme/typography.dart';

/// Asks the person to confirm an action. Resolves to true only when they tap
/// the confirm button; Cancel (focused by default), the back button and tapping
/// outside all resolve to false. When [isDestructive] is true (the default),
/// the confirm button uses the error delete look; otherwise it uses the normal
/// primary button look.
Future<bool> confirmDestructive(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
  bool isDestructive = true,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        backgroundColor: AppColors.surfaceContainer,
        // A long title (a routine name) or 200% text scrolls; the buttons below
        // stay on screen.
        scrollable: true,
        title: Text(title, style: AppTypography.titleLarge),
        content: Text(
          message,
          style: AppTypography.bodyMedium.copyWith(color: AppColors.onSurface),
        ),
        actionsOverflowDirection: VerticalDirection.down,
        actionsOverflowButtonSpacing: 8,
        actions: [
          TextButton(
            autofocus: true,
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: AppColors.primary,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(cancelLabel),
          ),
          ElevatedButton(
            style: isDestructive
                ? ElevatedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    backgroundColor: AppColors.errorContainer,
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.error),
                    elevation: 0,
                  )
                : ElevatedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.onPrimary,
                    elevation: 0,
                  ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return confirmed ?? false;
}
