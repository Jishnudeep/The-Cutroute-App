import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_card.dart';
import '../features/reviews/review_logic.dart';
import '../features/reviews/review_models.dart';
import '../features/reviews/review_providers.dart';
import '../features/reviews/review_widgets.dart';

class AiReviewsHubScreen extends ConsumerStatefulWidget {
  const AiReviewsHubScreen({super.key});

  @override
  ConsumerState<AiReviewsHubScreen> createState() => _AiReviewsHubScreenState();
}

class _AiReviewsHubScreenState extends ConsumerState<AiReviewsHubScreen>
    with WidgetsBindingObserver {
  Timer? _midnightTimer;
  bool _isCheckingConsent = false;
  bool _openingReview = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnightTick();
    Future.microtask(() {
      if (!mounted) return;
      ref.read(reviewsControllerProvider.notifier).onTabEntered();
    });
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _scheduleMidnightTick();
      unawaited(
        ref
            .read(reviewsControllerProvider.notifier)
            .syncClockIfNeeded(forceQuota: true),
      );
      setState(() {});
    }
  }

  void _scheduleMidnightTick() {
    _midnightTimer?.cancel();
    final now = ref.read(reviewsClockProvider)();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    final delay =
        nextMidnight.difference(now) + const Duration(milliseconds: 50);
    if (delay.isNegative) return;
    _midnightTimer = Timer(delay, () {
      if (!mounted) return;
      _scheduleMidnightTick();
      unawaited(
        ref.read(reviewsControllerProvider.notifier).syncClockIfNeeded(),
      );
      setState(() {});
    });
  }

  void _handleBack() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go('/progress');
      }
      return;
    }
    Navigator.of(context).maybePop();
  }

  void _openReview(Review review) {
    if (_openingReview) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _openingReview = true;
    context.push('/ai-reviews/review', extra: review);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openingReview = false;
    });
  }

  Future<void> _onTapActionRow(ReviewType type, Review? existingToday) async {
    if (_isCheckingConsent) return;
    final state = ref.read(reviewsControllerProvider);
    if (state.generatingType != null) return;

    final controller = ref.read(reviewsControllerProvider.notifier);
    controller.clearActionFailure();

    if (existingToday != null) {
      _openReview(existingToday);
      return;
    }

    if (state.isOutOfQuota) return;

    await _requestReview(type);
  }

  Future<void> _requestReview(ReviewType type) async {
    if (_isCheckingConsent) return;
    final controller = ref.read(reviewsControllerProvider.notifier);
    controller.clearActionFailure();
    final consentStore = ref.read(reviewConsentStoreProvider);

    setState(() {
      _isCheckingConsent = true;
    });
    var allowed = false;
    try {
      allowed = await ensureReviewGoogleConsent(context, consentStore);
    } finally {
      if (mounted) {
        setState(() {
          _isCheckingConsent = false;
        });
      }
    }
    if (!allowed || !mounted) return;

    final created = await controller.createReview(type);
    if (!mounted || created == null) return;
    final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
    if (!isCurrentRoute) return;
    _openReview(created);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(reviewsControllerProvider);
    final isBusy = _isCheckingConsent || state.generatingType != null;
    final canPop = GoRouter.maybeOf(context)?.canPop() ?? true;
    final quota = state.quota;
    final dailyWorkoutToday = state.findForToday(ReviewType.dailyWorkout);
    final dailyMealToday = state.findForToday(ReviewType.dailyMeal);
    final weeklyToday = state.findForToday(ReviewType.weekly);

    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          GoRouter.maybeOf(context)?.go('/progress');
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surfaceContainerLow,
          scrolledUnderElevation: 0,
          elevation: 0,
          automaticallyImplyLeading: false,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            tooltip: 'Back',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: _handleBack,
          ),
          title: Text(
            'AI Reviews',
            style: AppTypography.titleLarge.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: SafeArea(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () =>
                ref.read(reviewsControllerProvider.notifier).refresh(),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Get a short written review of what you logged.',
                    style: AppTypography.bodyLarge.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  if (quota != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      formatReviewQuotaLine(quota),
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  _ActionRowCard(
                    title: "Review today's workout",
                    defaultSubtitle:
                        'Looks at the sets you logged and how hard it felt.',
                    icon: Icons.fitness_center,
                    existingToday: dailyWorkoutToday,
                    isGeneratingThis:
                        state.generatingType == ReviewType.dailyWorkout,
                    isBusy: isBusy,
                    disabledByQuota:
                        state.isOutOfQuota && dailyWorkoutToday == null,
                    onTap: () => _onTapActionRow(
                      ReviewType.dailyWorkout,
                      dailyWorkoutToday,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _ActionRowCard(
                    title: "Review today's meals",
                    defaultSubtitle:
                        'Looks at what you ate and your daily targets.',
                    icon: Icons.restaurant,
                    existingToday: dailyMealToday,
                    isGeneratingThis:
                        state.generatingType == ReviewType.dailyMeal,
                    isBusy: isBusy,
                    disabledByQuota:
                        state.isOutOfQuota && dailyMealToday == null,
                    onTap: () =>
                        _onTapActionRow(ReviewType.dailyMeal, dailyMealToday),
                  ),
                  const SizedBox(height: 12),
                  _ActionRowCard(
                    title: 'Review this week',
                    defaultSubtitle: 'Looks at the last 7 days.',
                    icon: Icons.calendar_view_week,
                    existingToday: weeklyToday,
                    isGeneratingThis: state.generatingType == ReviewType.weekly,
                    isBusy: isBusy,
                    disabledByQuota: state.isOutOfQuota && weeklyToday == null,
                    onTap: () =>
                        _onTapActionRow(ReviewType.weekly, weeklyToday),
                  ),
                  if (state.actionFailure != null) ...[
                    const SizedBox(height: 12),
                    ReviewActionFailureBox(
                      failure: state.actionFailure!,
                      onRetry:
                          state.actionFailure!.canRetry &&
                              state.lastFailedType != null &&
                              !isBusy &&
                              !state.isOutOfQuota
                          ? () => _requestReview(state.lastFailedType!)
                          : null,
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    "Reviews are written by AI (Google's Gemini) from what you logged. They can be wrong.",
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Semantics(
                    header: true,
                    child: Text(
                      'Last 30 days',
                      style: AppTypography.titleLarge.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _RecentReviewsSection(
                    state: state,
                    onOpenReview: _openReview,
                    onRetryLoad: () => ref
                        .read(reviewsControllerProvider.notifier)
                        .loadReviews(),
                    onRetryRefresh: () =>
                        ref.read(reviewsControllerProvider.notifier).refresh(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionRowCard extends StatelessWidget {
  final String title;
  final String defaultSubtitle;
  final IconData icon;
  final Review? existingToday;
  final bool isGeneratingThis;
  final bool isBusy;
  final bool disabledByQuota;
  final VoidCallback onTap;

  const _ActionRowCard({
    required this.title,
    required this.defaultSubtitle,
    required this.icon,
    required this.existingToday,
    required this.isGeneratingThis,
    required this.isBusy,
    required this.disabledByQuota,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final subtitle = isGeneratingThis
        ? 'Writing your review. This can take up to 20 seconds.'
        : (existingToday != null ? 'Ready. Tap to read it.' : defaultSubtitle);
    final isDisabled = isBusy || disabledByQuota;
    final isMuted = (isBusy && !isGeneratingThis) || disabledByQuota;

    return Semantics(
      button: true,
      enabled: !isDisabled,
      liveRegion: isGeneratingThis,
      label: '$title. $subtitle',
      onTap: isDisabled ? null : onTap,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: KineticCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          isInteractive: true,
          onTap: isDisabled ? null : onTap,
          child: Opacity(
            opacity: isMuted ? 0.5 : 1.0,
            child: Row(
              children: [
                if (isGeneratingThis)
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: AppColors.primary,
                    ),
                  )
                else
                  ExcludeSemantics(
                    child: Icon(icon, color: AppColors.primary, size: 24),
                  ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppTypography.titleMedium.copyWith(
                          color: AppColors.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: AppTypography.bodyMedium.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ExcludeSemantics(
                  child: Icon(
                    Icons.chevron_right,
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentReviewsSection extends StatelessWidget {
  final ReviewsState state;
  final ValueChanged<Review> onOpenReview;
  final VoidCallback onRetryLoad;
  final VoidCallback onRetryRefresh;

  const _RecentReviewsSection({
    required this.state,
    required this.onOpenReview,
    required this.onRetryLoad,
    required this.onRetryRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final reviews = state.reviews;
    if (reviews == null) {
      if (state.isLoading) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          ),
        );
      }
      if (state.loadError != null) {
        return ErrorBanner(
          userMessageFor(state.loadError!),
          onRetry: onRetryLoad,
        );
      }
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.refreshError != null) ...[
          ErrorBanner(
            userMessageFor(state.refreshError!),
            onRetry: onRetryRefresh,
          ),
          const SizedBox(height: 12),
        ],
        if (reviews.isEmpty)
          KineticCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'No reviews yet. Log a workout or a meal first, then ask for a review here.',
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppColors.onSurface,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.outline),
                      ),
                      onPressed: () => context.go('/workouts'),
                      child: const Text('Go to Workouts'),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.outline),
                      ),
                      onPressed: () => context.go('/nutrition'),
                      child: const Text('Go to Nutrition'),
                    ),
                  ],
                ),
              ],
            ),
          )
        else
          for (var i = 0; i < reviews.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _ReviewListRow(
              review: reviews[i],
              today: state.today,
              onTap: () => onOpenReview(reviews[i]),
            ),
          ],
      ],
    );
  }
}

class _ReviewListRow extends StatelessWidget {
  final Review review;
  final DateTime today;
  final VoidCallback onTap;

  const _ReviewListRow({
    required this.review,
    required this.today,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final title = reviewTitle(review.reviewType);
    final dayLabel = formatReviewDayLabel(review, today);
    final preview = reviewPreviewText(review);

    return Semantics(
      button: true,
      label: '$title, $dayLabel. $preview',
      onTap: onTap,
      excludeSemantics: true,
      child: KineticCard(
        padding: const EdgeInsets.all(16),
        isInteractive: true,
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.titleMedium.copyWith(
                      color: AppColors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dayLabel,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    preview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ExcludeSemantics(
              child: Icon(
                Icons.chevron_right,
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
