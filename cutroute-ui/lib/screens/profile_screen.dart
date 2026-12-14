import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_card.dart';
import '../features/auth/auth_controller.dart';
import '../features/profile/daily_targets_card.dart';
import '../features/profile/profile_models.dart';
import '../features/profile/profile_repository.dart';

/// Who is signed in, their saved daily targets, a link to edit details, and
/// the way out. Sign out stays visible and usable in every state.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final planState = ref.watch(profilePlanControllerProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceContainerLow,
        scrolledUnderElevation: 0,
        elevation: 0,
        title: Text(
          'Profile',
          style: AppTypography.displaySmall.copyWith(
            fontSize: 18,
            color: AppColors.primary,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  profileAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (err, _) {
                      debugPrint('Failed to load profile: $err');
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 24),
                        child: ErrorBanner(
                          userMessageFor(err),
                          onRetry: () => ref.invalidate(profileProvider),
                        ),
                      );
                    },
                    data: (profile) {
                      final calc = planState.lastCalculatedProfile;
                      final displayProfile =
                          (calc != null && profile.hasSameTargetsAs(calc))
                          ? profile.withFloorApplied(
                              profile.floorApplied ?? calc.floorApplied,
                            )
                          : profile;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (profile.email != null) ...[
                            KineticCard(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Signed in as',
                                    style: AppTypography.bodySmall.copyWith(
                                      color: AppColors.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    profile.email!,
                                    style: AppTypography.titleMedium.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          _DailyTargetsSection(
                            profile: displayProfile,
                            planState: planState,
                            onRecalculate: () => ref
                                .read(profilePlanControllerProvider.notifier)
                                .calculatePlan(),
                          ),
                          const SizedBox(height: 16),
                          KineticButton(
                            text: 'Change my details',
                            variant: KineticButtonVariant.secondary,
                            onPressed: () => context.push('/profile/details'),
                          ),
                          const SizedBox(height: 24),
                        ],
                      );
                    },
                  ),
                  KineticButton(
                    text: 'Sign out',
                    variant: KineticButtonVariant.secondary,
                    onPressed: () =>
                        ref.read(authControllerProvider.notifier).signOut(),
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

class _DailyTargetsSection extends StatelessWidget {
  final Profile profile;
  final ProfilePlanState planState;
  final VoidCallback onRecalculate;

  const _DailyTargetsSection({
    required this.profile,
    required this.planState,
    required this.onRecalculate,
  });

  @override
  Widget build(BuildContext context) {
    final missing = profile.missingPlanDetails;
    final canRecalculate = profile.goal != null && missing.isEmpty;

    return KineticCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Daily targets',
            style: AppTypography.titleLarge.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          if (profile.dailyCalorieTarget != null)
            DailyTargetsSummaryBody(profile: profile)
          else if (profile.goal == null)
            Text(
              'No daily targets yet. Set a goal to see how much is left each day.',
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            )
          else if (missing.isNotEmpty)
            Text(
              formatMissingDetailsMessage(missing),
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            )
          else
            Text(
              'No daily targets yet.',
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          if (planState.error != null) ...[
            const SizedBox(height: 16),
            ErrorBanner(
              userMessageFor(planState.error!),
              onRetry: planState.canRetry ? onRecalculate : null,
            ),
          ],
          if (canRecalculate) ...[
            const SizedBox(height: 16),
            KineticButton(
              text: 'Work out again',
              isLoading: planState.isCalculating,
              onPressed: onRecalculate,
            ),
          ],
        ],
      ),
    );
  }
}
