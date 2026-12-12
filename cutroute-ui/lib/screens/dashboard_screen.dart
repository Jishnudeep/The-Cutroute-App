import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_bottom_nav.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_card.dart';
import '../features/profile/profile_models.dart';
import '../features/profile/profile_repository.dart';
import 'workouts_routines_screen.dart' show workoutCalendarProvider;

/// The Home tab. It shows only what the user has saved (weight numbers)
/// and what the server knows about their workouts. Nothing here is a sample.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceContainerLow,
        scrolledUnderElevation: 0,
        elevation: 0,
        title: Text(
          'Home',
          style: AppTypography.displaySmall.copyWith(
            fontSize: 18,
            color: AppColors.primary,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
          bottom: 120,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            profileAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) {
                debugPrint('Failed to load profile: $err');
                return ErrorBanner(
                  userMessageFor(err),
                  onRetry: () => ref.invalidate(profileProvider),
                );
              },
              data: (profile) => _DetailsCard(profile: profile),
            ),
            const SizedBox(height: 24),
            const _WorkoutsCard(),
          ],
        ),
      ),
      extendBody: true,
      bottomNavigationBar: const KineticBottomNav(currentIndex: 0),
    );
  }
}

class _DetailsCard extends StatelessWidget {
  final Profile profile;

  const _DetailsCard({required this.profile});

  static String _kg(double value) => '${value.toStringAsFixed(1)} kg';

  @override
  Widget build(BuildContext context) {
    final weight = profile.weightKg;
    final target = profile.targetWeightKg;
    final hasAny = weight != null || target != null;

    return KineticCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (weight != null)
            _NumberRow(label: 'Current weight', value: _kg(weight)),
          if (weight != null && target != null) const SizedBox(height: 16),
          if (target != null)
            _NumberRow(label: 'Target weight', value: _kg(target)),
          if (!hasAny) ...[
            Text(
              'Add your details to see them here.',
              style: AppTypography.bodyLarge,
            ),
            const SizedBox(height: 16),
            KineticButton(
              text: 'Add details',
              variant: KineticButtonVariant.secondary,
              onPressed: () => context.push('/onboarding'),
            ),
          ],
        ],
      ),
    );
  }
}

class _NumberRow extends StatelessWidget {
  final String label;
  final String value;

  const _NumberRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTypography.bodyMedium),
          Text(
            value,
            style: AppTypography.headlineMedium.copyWith(
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkoutsCard extends ConsumerWidget {
  const _WorkoutsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final calendarAsync = ref.watch(workoutCalendarProvider);
    final now = DateTime.now();

    return KineticCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          calendarAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, _) {
              debugPrint('Failed to load workout calendar: $err');
              return ErrorBanner(
                userMessageFor(err),
                onRetry: () => ref.invalidate(workoutCalendarProvider),
              );
            },
            data: (dates) {
              final days = dates
                  .where((d) => d.year == now.year && d.month == now.month)
                  .map((d) => d.day)
                  .toSet()
                  .length;
              final text = days == 0
                  ? 'No workouts yet. Start your first one.'
                  : 'You trained $days ${days == 1 ? 'day' : 'days'} this month.';
              return Text(text, style: AppTypography.bodyLarge);
            },
          ),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: KineticButton(
              text: 'Go to Workouts',
              onPressed: () => context.go('/workouts'),
            ),
          ),
        ],
      ),
    );
  }
}
