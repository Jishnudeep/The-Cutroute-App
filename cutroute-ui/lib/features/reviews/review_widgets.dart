import 'package:flutter/material.dart';
import '../../core/theme/colors.dart';
import '../../core/theme/typography.dart';
import '../../core/utils/consent_store.dart';
import '../../core/widgets/error_banner.dart';
import 'review_logic.dart';

Future<bool> _showReviewGoogleConsentDialog(BuildContext context) async {
  final accepted = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.surfaceContainerHigh,
      scrollable: true,
      title: const Text('Your log is sent to Google'),
      content: Text(
        'To write a review, CutRoute sends what you logged for that day or week '
        '(workouts, meals, cardio, steps, weight, your goal and daily targets) '
        "to Google's Gemini service. Google may keep it, use it to improve its "
        'products, and have people review it. Your private workout notes are never sent.',
        style: AppTypography.bodyMedium.copyWith(color: AppColors.onSurface),
      ),
      actionsOverflowDirection: VerticalDirection.down,
      actionsOverflowButtonSpacing: 8,
      actions: [
        TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            foregroundColor: AppColors.primary,
          ),
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Not now'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.onPrimary,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Continue'),
        ),
      ],
    ),
  );
  return accepted == true;
}

/// Ensures the user has accepted the Google Gemini notice before any request
/// that triggers a model call (`create` or `redo`).
Future<bool> ensureReviewGoogleConsent(
  BuildContext context,
  ConsentStore consentStore,
) async {
  var hasConsent = false;
  try {
    hasConsent = await consentStore.hasAccepted();
  } catch (e) {
    debugPrint('Failed to check review consent: ${e.runtimeType}');
    hasConsent = false;
  }
  if (!context.mounted) return false;
  if (hasConsent) return true;
  final agreed = await _showReviewGoogleConsentDialog(context);
  if (!agreed || !context.mounted) return false;
  try {
    await consentStore.markAccepted();
  } catch (e) {
    debugPrint('Failed to save review consent: ${e.runtimeType}');
  }
  return context.mounted;
}

/// Plain informational notice box (e.g. 422 too-little-data responses).
class ReviewNoticeBox extends StatelessWidget {
  final String message;

  const ReviewNoticeBox({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.outline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ExcludeSemantics(
            child: Icon(Icons.info_outline, color: AppColors.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                message,
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.onSurface,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Renders either [ReviewNoticeBox] (for 422 notices) or [ErrorBanner].
class ReviewActionFailureBox extends StatelessWidget {
  final ReviewActionFailure failure;
  final VoidCallback? onRetry;

  const ReviewActionFailureBox({
    super.key,
    required this.failure,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    if (failure.isNotice) {
      return ReviewNoticeBox(message: failure.message);
    }
    return ErrorBanner(failure.message, onRetry: onRetry);
  }
}
