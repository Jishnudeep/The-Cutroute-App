import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/widgets/kinetic_card.dart';
import '../features/nutrition/nutrition_providers.dart';
import '../features/profile/onboarding_widgets.dart';
import '../features/profile/profile_repository.dart';

/// Step 2 of 3: just track workouts, or work towards a goal.
/// "Tracking only" finishes onboarding; the goal path continues to step 3.
class AppPurposeScreen extends ConsumerStatefulWidget {
  const AppPurposeScreen({super.key});

  @override
  ConsumerState<AppPurposeScreen> createState() => _AppPurposeScreenState();
}

class _AppPurposeScreenState extends ConsumerState<AppPurposeScreen> {
  bool _saving = false;
  String? _error;

  Future<void> _trackingOnly() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(profileRepositoryProvider).update({
        'goal': null,
        'onboarding_completed': true,
      });
      if (!mounted) return;
      ref.invalidate(profileProvider);
      ref.invalidate(nutritionDayControllerProvider);
      context.go('/today');
    } catch (e) {
      debugPrint('Onboarding tracking-only save failed: $e');
      if (mounted) setState(() => _error = userMessageFor(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      step: 2,
      title: 'What would you like to do?',
      subtitle: 'Pick one. You can change it later.',
      errorMessage: _error,
      onRetry: _trackingOnly,
      saving: _saving,
      children: [
        _PurposeCard(
          icon: Icons.insights,
          title: 'Tracking only',
          description:
              'Log your workouts and see how you recover. No goal needed.',
          showSpinner: _saving,
          onTap: _saving ? null : _trackingOnly,
        ),
        const SizedBox(height: 16),
        _PurposeCard(
          icon: Icons.track_changes,
          title: 'Working towards a goal',
          description:
              'Tell us what you are aiming for, like losing weight or building muscle.',
          onTap: _saving ? null : () => context.push('/goal-details'),
        ),
      ],
    );
  }
}

class _PurposeCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final bool showSpinner;
  final VoidCallback? onTap;

  const _PurposeCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
    this.showSpinner = false,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: '$title. $description',
      excludeSemantics: true,
      onTap: onTap,
      child: KineticCard(
        isInteractive: true,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: OrangeColors.accent, size: 32),
            const SizedBox(height: 16),
            Text(
              title,
              style: OrangeTypography.screenTitle.copyWith(fontSize: 20),
            ),
            const SizedBox(height: 8),
            Text(description, style: OrangeTypography.bodyMuted),
            const SizedBox(height: 16),
            if (showSpinner)
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: OrangeColors.accent,
                ),
              )
            else
              Row(
                children: [
                  Flexible(
                    child: Text(
                      'Choose this',
                      style: OrangeTypography.bodyMuted.copyWith(
                        color: OrangeColors.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.arrow_forward,
                    size: 16,
                    color: OrangeColors.accent,
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
