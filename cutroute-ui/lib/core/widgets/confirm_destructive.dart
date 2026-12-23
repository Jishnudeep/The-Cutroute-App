import 'package:flutter/material.dart';
import '../theme/orange_theme.dart';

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
  final confirmed = await showOrangeDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        backgroundColor: OrangeColors.card,
        // A long title (a routine name) or 200% text scrolls; the buttons below
        // stay on screen.
        scrollable: true,
        title: Text(title, style: OrangeTypography.screenTitle),
        content: Text(message, style: OrangeTypography.body),
        actionsOverflowDirection: VerticalDirection.down,
        actionsOverflowButtonSpacing: 8,
        actions: [
          TextButton(
            autofocus: true,
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: OrangeColors.textSecondary,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(cancelLabel),
          ),
          ElevatedButton(
            style: isDestructive
                ? ElevatedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    backgroundColor: OrangeColors.errorContainer,
                    foregroundColor: OrangeColors.error,
                    foregroundBuilder: roomForWrappedLabel,
                    side: const BorderSide(color: OrangeColors.error),
                    elevation: 0,
                  )
                : ElevatedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    backgroundColor: OrangeColors.accent,
                    foregroundColor: OrangeColors.onAccent,
                    foregroundBuilder: roomForWrappedLabel,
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
