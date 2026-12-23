import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_card.dart';
import '../features/nutrition/nutrition_providers.dart';
import '../features/profile/daily_targets_card.dart';
import '../features/profile/profile_models.dart';
import '../features/profile/profile_repository.dart';

/// Shown after onboarding step 3 when a goal is set, or opened directly via
/// `/daily-targets`. Shows either the calculated daily targets or what details
/// are still missing.
class DailyTargetsScreen extends ConsumerStatefulWidget {
  final Profile? initialProfile;

  const DailyTargetsScreen({super.key, this.initialProfile});

  @override
  ConsumerState<DailyTargetsScreen> createState() => _DailyTargetsScreenState();
}

class _DailyTargetsScreenState extends ConsumerState<DailyTargetsScreen> {
  Profile? _overrideProfile;
  bool _reloadFromProvider = false;
  bool _calculating = false;
  String? _planError;
  bool _planErrorCanRetry = false;

  Future<void> _workOutTargets() async {
    if (_calculating) return;
    final repo = ref.read(profileRepositoryProvider);
    final planController = ref.read(profilePlanControllerProvider.notifier);
    setState(() {
      _calculating = true;
      _planError = null;
      _planErrorCanRetry = false;
    });
    try {
      final calculated = await repo.calculatePlan();
      if (!mounted) return;
      planController.recordCalculatedPlan(calculated);
      ref.invalidate(profileProvider);
      ref.invalidate(nutritionDayControllerProvider);
      setState(() {
        _calculating = false;
        _reloadFromProvider = false;
        _overrideProfile = calculated;
      });
    } catch (e) {
      debugPrint('Daily targets calculate-plan failed: $e');
      if (!mounted) return;
      final isRefused = e is ApiException && e.statusCode == 422;
      setState(() {
        _calculating = false;
        _planError = isRefused ? e.userMessage : userMessageFor(e);
        _planErrorCanRetry = !isRefused;
      });
    }
  }

  void _closeScreen(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
    } else if (router != null) {
      router.go('/workouts');
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final passed = _reloadFromProvider
        ? null
        : (_overrideProfile ?? widget.initialProfile);
    final profileAsync = passed == null ? ref.watch(profileProvider) : null;
    final canPop = GoRouter.maybeOf(context)?.canPop() ?? false;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceContainerLow,
        scrolledUnderElevation: 0,
        elevation: 0,
        automaticallyImplyLeading: canPop,
        title: Text(
          'Your daily targets',
          style: AppTypography.titleLarge.copyWith(
            color: AppColors.primary,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: passed != null
            ? _buildBody(context, passed)
            : profileAsync!.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) {
                  debugPrint('Failed to load daily targets: $err');
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ErrorBanner(
                              userMessageFor(err),
                              onRetry: () => ref.invalidate(profileProvider),
                            ),
                            const SizedBox(height: 16),
                            KineticButton(
                              text: 'Not now',
                              variant: KineticButtonVariant.secondary,
                              onPressed: () => _closeScreen(context),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
                data: (profile) => _buildBody(context, profile),
              ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, Profile profile) {
    final missing = profile.missingPlanDetails;
    final showTargets = profile.dailyCalorieTarget != null && missing.isEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: showTargets
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DailyTargetsCard(profile: profile),
                    const SizedBox(height: 24),
                    KineticButton(
                      text: 'Start tracking',
                      onPressed: () => _closeScreen(context),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    KineticCard(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        missing.isNotEmpty
                            ? formatMissingDetailsMessage(missing)
                            : 'No daily targets yet.',
                        style: AppTypography.bodyLarge,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (missing.isNotEmpty)
                      KineticButton(
                        text: 'Add details',
                        onPressed: () async {
                          final updated = await context.push<Profile>(
                            '/profile/details',
                          );
                          if (!mounted) return;
                          if (updated != null) {
                            setState(() {
                              _reloadFromProvider = false;
                              _overrideProfile = updated;
                              _planError = null;
                              _planErrorCanRetry = false;
                            });
                          } else {
                            setState(() {
                              _overrideProfile = null;
                              _reloadFromProvider = true;
                              _planError = null;
                              _planErrorCanRetry = false;
                            });
                            ref.invalidate(profileProvider);
                          }
                        },
                      )
                    else ...[
                      if (_planError != null) ...[
                        ErrorBanner(
                          _planError!,
                          onRetry: _planErrorCanRetry ? _workOutTargets : null,
                        ),
                        const SizedBox(height: 16),
                      ],
                      KineticButton(
                        text: 'Work out my targets',
                        isLoading: _calculating,
                        onPressed: _workOutTargets,
                      ),
                    ],
                    const SizedBox(height: 12),
                    KineticButton(
                      text: 'Not now',
                      variant: KineticButtonVariant.secondary,
                      onPressed: _calculating
                          ? null
                          : () => _closeScreen(context),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
