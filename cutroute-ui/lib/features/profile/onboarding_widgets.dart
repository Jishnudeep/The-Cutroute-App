import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/colors.dart';
import '../../core/theme/orange_theme.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/error_banner.dart';
import '../../core/widgets/kinetic_button.dart';
import 'profile_repository.dart';

/// The three onboarding screens share this count.
const int onboardingStepCount = 3;

/// "Skip for now": marks onboarding done and goes to Today at once.
/// The save is best effort and never blocks the user.
void skipOnboarding(BuildContext context, WidgetRef ref) {
  final repo = ref.read(profileRepositoryProvider);
  unawaited(
    repo
        .update({'onboarding_completed': true})
        .then<void>(
          (_) {},
          onError: (Object e) {
            debugPrint('Skip for now could not be saved: $e');
          },
        ),
  );
  context.go('/today');
}

class OnboardingStepHeader extends StatelessWidget {
  final int step;

  const OnboardingStepHeader({super.key, required this.step});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Step $step of $onboardingStepCount',
          style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: Row(
            children: [
              for (var i = 1; i <= onboardingStepCount; i++) ...[
                if (i > 1) const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    height: 6,
                    decoration: BoxDecoration(
                      color: i <= step
                          ? AppColors.primary
                          : AppColors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// A selectable row (one choice out of a few). At least 56 dp tall, grows
/// with the text size.
class ChoiceTile extends StatelessWidget {
  final String label;
  final String? description;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  final Color accentColor;

  const ChoiceTile({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.description,
    this.icon,
    this.accentColor = OrangeColors.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: description == null ? label : '$label. $description',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? OrangeColors.raised : OrangeColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? accentColor : OrangeColors.outline,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Icon(
                      icon,
                      color: selected
                          ? accentColor
                          : OrangeColors.textSecondary,
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: OrangeTypography.cardTitle.copyWith(
                            color: selected ? accentColor : OrangeColors.text,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w600,
                          ),
                        ),
                        if (description != null)
                          Text(description!, style: OrangeTypography.bodyMuted),
                      ],
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: 8),
                    Icon(Icons.check_circle, color: accentColor),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared frame for the three onboarding screens: step counter, title,
/// scrolling content, and a bottom bar with the save error, the main
/// button and "Skip for now".
class OnboardingScaffold extends ConsumerWidget {
  final int step;
  final String title;
  final String subtitle;
  final List<Widget> children;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final String? primaryText;
  final VoidCallback? onPrimary;
  final bool saving;
  final bool showBack;

  const OnboardingScaffold({
    super.key,
    required this.step,
    required this.title,
    required this.subtitle,
    required this.children,
    this.errorMessage,
    this.onRetry,
    this.primaryText,
    this.onPrimary,
    this.saving = false,
    this.showBack = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = GoRouter.maybeOf(context);
    final canGoBack = showBack && (router?.canPop() ?? false);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: canGoBack
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Back',
                onPressed: () => router!.pop(),
              )
            : null,
        title: Text(
          'CutRoute',
          style: AppTypography.titleLarge.copyWith(
            fontWeight: FontWeight.w900,
            color: AppColors.primary,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        OnboardingStepHeader(step: step),
                        const SizedBox(height: 24),
                        Text(title, style: AppTypography.headlineMedium),
                        const SizedBox(height: 8),
                        Text(
                          subtitle,
                          style: AppTypography.bodyLarge.copyWith(
                            color: AppColors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 24),
                        ...children,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // The bar can grow with large text and a long error, so it
            // scrolls inside half the screen instead of squeezing the form.
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.5,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (errorMessage != null) ...[
                          ErrorBanner(errorMessage!, onRetry: onRetry),
                          const SizedBox(height: 12),
                        ],
                        if (primaryText != null)
                          KineticButton(
                            text: primaryText!,
                            isLoading: saving,
                            onPressed: onPrimary,
                          ),
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            foregroundColor: AppColors.onSurface,
                          ),
                          onPressed: saving
                              ? null
                              : () => skipOnboarding(context, ref),
                          child: Text(
                            'Skip for now',
                            style: AppTypography.titleMedium.copyWith(
                              color: AppColors.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
