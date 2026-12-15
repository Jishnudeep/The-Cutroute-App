import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/confirm_destructive.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_card.dart';
import '../features/reviews/review_logic.dart';
import '../features/reviews/review_models.dart';
import '../features/reviews/review_providers.dart';
import '../features/reviews/review_widgets.dart';

class ReviewDetailScreen extends ConsumerStatefulWidget {
  final Review review;

  const ReviewDetailScreen({super.key, required this.review});

  @override
  ConsumerState<ReviewDetailScreen> createState() => _ReviewDetailScreenState();
}

class _ReviewDetailScreenState extends ConsumerState<ReviewDetailScreen> {
  late Review _displayedReview;
  ReviewActionFailure? _redoFailure;
  bool _isCheckingConsent = false;

  @override
  void initState() {
    super.initState();
    _displayedReview = widget.review;
  }

  Future<bool> _ensureConsent() async {
    if (_isCheckingConsent) return false;
    final consentStore = ref.read(reviewConsentStoreProvider);
    setState(() {
      _isCheckingConsent = true;
    });
    try {
      return await ensureReviewGoogleConsent(context, consentStore);
    } finally {
      if (mounted) {
        setState(() {
          _isCheckingConsent = false;
        });
      }
    }
  }

  Future<void> _confirmAndRedo(Review currentReview) async {
    if (_isCheckingConsent) return;
    final isRedoing = ref
        .read(reviewsControllerProvider)
        .redoingIds
        .contains(currentReview.id);
    if (isRedoing) return;

    final allowed = await _ensureConsent();
    if (!allowed || !mounted) return;

    final confirmed = await confirmDestructive(
      context,
      title: 'Write this review again?',
      message: 'The new review replaces this one.',
      confirmLabel: 'Redo',
      isDestructive: false,
    );
    if (!confirmed || !mounted) return;
    await _performRedo(currentReview);
  }

  Future<void> _retryRedo(Review currentReview) async {
    if (_isCheckingConsent) return;
    final isRedoing = ref
        .read(reviewsControllerProvider)
        .redoingIds
        .contains(currentReview.id);
    if (isRedoing) return;

    final allowed = await _ensureConsent();
    if (!allowed || !mounted) return;
    await _performRedo(currentReview);
  }

  Future<void> _performRedo(Review currentReview) async {
    final controller = ref.read(reviewsControllerProvider.notifier);
    setState(() {
      _redoFailure = null;
    });
    final result = await controller.redoReview(currentReview);
    if (!mounted) return;
    if (result.review != null) {
      setState(() {
        _displayedReview = result.review!;
        _redoFailure = null;
      });
    } else if (result.failure != null) {
      setState(() {
        _redoFailure = result.failure;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(reviewsControllerProvider);
    final liveReview = state.findById(_displayedReview.id);
    final activeReview = liveReview ?? _displayedReview;
    final isRedoing = state.redoingIds.contains(activeReview.id);

    final title = reviewTitle(activeReview.reviewType);
    final dayLabel = formatReviewDayLabel(activeReview, state.today);
    final writtenAt = formatWrittenAtLabel(activeReview.updatedAt, state.today);
    final parsed = parseReviewText(activeReview.reviewText);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceContainerLow,
        scrolledUnderElevation: 0,
        elevation: 0,
        title: Text(
          title,
          style: AppTypography.titleLarge.copyWith(
            color: AppColors.primary,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                dayLabel,
                style: AppTypography.headlineMedium.copyWith(
                  color: AppColors.onSurface,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ExcludeSemantics(
                    child: Icon(
                      Icons.auto_awesome,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Written by AI',
                      style: AppTypography.labelLarge.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                writtenAt,
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
              if (_redoFailure != null) ...[
                const SizedBox(height: 16),
                ReviewActionFailureBox(
                  failure: _redoFailure!,
                  onRetry:
                      _redoFailure!.canRetry &&
                          !isRedoing &&
                          !_isCheckingConsent
                      ? () => _retryRedo(activeReview)
                      : null,
                ),
              ],
              const SizedBox(height: 20),
              KineticCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (parsed.summary.isNotEmpty)
                      Text(
                        parsed.summary,
                        style: AppTypography.bodyLarge.copyWith(
                          color: AppColors.onSurface,
                        ),
                      ),
                    if (parsed.wentWell.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Semantics(
                        header: true,
                        child: Text(
                          'What went well',
                          style: AppTypography.titleMedium.copyWith(
                            color: AppColors.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final item in parsed.wentWell)
                        _BulletItem(text: item),
                    ],
                    if (parsed.tryNext.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Semantics(
                        header: true,
                        child: Text(
                          'Try next',
                          style: AppTypography.titleMedium.copyWith(
                            color: AppColors.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final item in parsed.tryNext)
                        _BulletItem(text: item),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'This review can be wrong. It is not medical advice.',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              KineticButton(
                text: 'Redo',
                variant: KineticButtonVariant.secondary,
                isLoading: isRedoing,
                onPressed: (_isCheckingConsent || isRedoing)
                    ? null
                    : () => _confirmAndRedo(activeReview),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BulletItem extends StatelessWidget {
  final String text;

  const _BulletItem({required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '• ',
            style: AppTypography.bodyLarge.copyWith(color: AppColors.primary),
          ),
          Expanded(
            child: Text(
              text,
              style: AppTypography.bodyLarge.copyWith(
                color: AppColors.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
