import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/utils/date_formatting.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_card.dart';
import '../features/auth/auth_controller.dart';
import '../features/cardio/cardio_validation.dart';
import '../features/nutrition/nutrition_providers.dart';
import '../features/profile/daily_targets_card.dart';
import '../features/profile/profile_models.dart';
import '../features/profile/profile_repository.dart';
import '../features/today/today_providers.dart';

/// Who is signed in, their saved daily targets, a link to edit details, and
/// the way out. Sign out stays visible and usable in every state.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final planState = ref.watch(profilePlanControllerProvider);

    return Scaffold(
      appBar: AppBar(
        scrolledUnderElevation: 0,
        title: Text('Profile', style: OrangeTypography.screenTitle),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  profileAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: OrangeColors.accent,
                        ),
                      ),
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
                                    style: OrangeTypography.cardSubtitle,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    profile.email!,
                                    style: OrangeTypography.cardTitle.copyWith(
                                      fontWeight: FontWeight.w700,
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
                            onEditStepGoal: () => _showStepGoalDialog(
                              context,
                              initialGoal: displayProfile.stepGoal,
                            ),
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

class _DailyTargetsSection extends ConsumerStatefulWidget {
  final Profile profile;
  final ProfilePlanState planState;
  final VoidCallback onRecalculate;
  final VoidCallback onEditStepGoal;

  const _DailyTargetsSection({
    required this.profile,
    required this.planState,
    required this.onRecalculate,
    required this.onEditStepGoal,
  });

  @override
  ConsumerState<_DailyTargetsSection> createState() =>
      _DailyTargetsSectionState();
}

class _DailyTargetsSectionState extends ConsumerState<_DailyTargetsSection> {
  bool _savingCardio = false;
  bool? _pendingCardioValue;
  bool? _confirmedCardioValue;
  String? _cardioError;

  @override
  void didUpdateWidget(covariant _DailyTargetsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.cardioAddsToBudget !=
        widget.profile.cardioAddsToBudget) {
      _confirmedCardioValue = null;
    }
  }

  Future<void> _toggleCardioAddsToBudget(bool next) async {
    if (_savingCardio) return;
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() {
      _savingCardio = true;
      _pendingCardioValue = next;
      _cardioError = null;
    });
    try {
      final updated = await container.read(profileRepositoryProvider).update({
        'cardio_adds_to_budget': next,
      });
      container.invalidate(profileProvider);
      container.invalidate(todaySummaryProvider);
      container.invalidate(nutritionDayControllerProvider);
      if (!mounted) return;
      setState(() {
        _savingCardio = false;
        _pendingCardioValue = null;
        _confirmedCardioValue = updated.cardioAddsToBudget;
      });
    } catch (e) {
      debugPrint('Failed to save cardio_adds_to_budget: ${e.runtimeType}');
      if (!mounted) return;
      final message =
          (e is ApiException &&
              e.statusCode == 503 &&
              e.message.trim().isNotEmpty)
          ? e.message.trim()
          : userMessageFor(e);
      setState(() {
        _savingCardio = false;
        _pendingCardioValue = null;
        _cardioError = message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final planState = widget.planState;
    final missing = profile.missingPlanDetails;
    final canRecalculate = profile.goal != null && missing.isEmpty;
    final stepGoal = profile.stepGoal;
    final stepGoalText = stepGoal != null
        ? '${formatCommaInt(stepGoal)} ${stepGoal == 1 ? 'step' : 'steps'}'
        : 'No step goal';
    final cardioSwitchValue =
        _pendingCardioValue ??
        _confirmedCardioValue ??
        profile.cardioAddsToBudget;

    return KineticCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Daily targets',
            style: OrangeTypography.screenTitle.copyWith(fontSize: 20),
          ),
          const SizedBox(height: 16),
          if (profile.dailyCalorieTarget != null)
            DailyTargetsSummaryBody(profile: profile)
          else if (profile.goal == null)
            Text(
              'No daily targets yet. Set a goal to see how much is left each day.',
              style: OrangeTypography.bodyMuted,
            )
          else if (missing.isNotEmpty)
            Text(
              formatMissingDetailsMessage(missing),
              style: OrangeTypography.bodyMuted,
            )
          else
            Text('No daily targets yet.', style: OrangeTypography.bodyMuted),
          const SizedBox(height: 16),
          const Divider(height: 1, color: OrangeColors.divider),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Step goal', style: OrangeTypography.cardTitle),
                    const SizedBox(height: 2),
                    Text(
                      stepGoalText,
                      style: OrangeTypography.bodyMuted.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: 'Edit step goal',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                color: OrangeColors.accent,
                onPressed: widget.onEditStepGoal,
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: OrangeColors.divider),
          const SizedBox(height: 4),
          SwitchListTile(
            key: const Key('cardio-budget-switch'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Add cardio calories to budget',
              style: OrangeTypography.cardTitle,
            ),
            subtitle: Text(
              "Calories you log in cardio raise that day's calorie budget",
              style: OrangeTypography.bodyMuted,
            ),
            value: cardioSwitchValue,
            onChanged: _savingCardio ? null : _toggleCardioAddsToBudget,
          ),
          if (_cardioError != null) ...[
            const SizedBox(height: 8),
            ErrorBanner(_cardioError!),
          ],
          if (planState.error != null) ...[
            const SizedBox(height: 16),
            ErrorBanner(
              userMessageFor(planState.error!),
              onRetry: planState.canRetry ? widget.onRecalculate : null,
            ),
          ],
          if (canRecalculate) ...[
            const SizedBox(height: 16),
            KineticButton(
              text: 'Work out again',
              isLoading: planState.isCalculating,
              onPressed: widget.onRecalculate,
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> _showStepGoalDialog(
  BuildContext context, {
  required int? initialGoal,
}) {
  return showOrangeDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _StepGoalDialog(initialGoal: initialGoal),
  );
}

class _StepGoalDialog extends ConsumerStatefulWidget {
  final int? initialGoal;

  const _StepGoalDialog({required this.initialGoal});

  @override
  ConsumerState<_StepGoalDialog> createState() => _StepGoalDialogState();
}

class _StepGoalDialogState extends ConsumerState<_StepGoalDialog> {
  late final TextEditingController _controller;
  String? _validationError;
  Object? _saveError;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialGoal != null ? widget.initialGoal!.toString() : '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _saveGoal(int? value) async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _saveError = null;
      _validationError = null;
    });
    try {
      await ref.read(profileRepositoryProvider).update({'step_goal': value});
      ref.invalidate(profileProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      debugPrint('Failed to save step goal: ${e.runtimeType}');
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _saveError = e;
      });
    }
  }

  void _onSave() {
    final parsed = parseStepsInput(_controller.text);
    if (parsed == null ||
        parsed < ProfileLimits.stepGoalMin ||
        parsed > ProfileLimits.stepGoalMax) {
      setState(() {
        _validationError = 'Enter a step goal from 1 to 100,000.';
        _saveError = null;
      });
      return;
    }
    _saveGoal(parsed);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isSaving,
      child: AlertDialog(
        scrollable: true,
        title: const Text('Step goal'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _controller,
              enabled: !_isSaving,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _onSave(),
              decoration: const InputDecoration(
                labelText: 'Daily steps',
                hintText: 'For example, 10,000',
              ),
              onChanged: (_) {
                if (_validationError != null) {
                  setState(() => _validationError = null);
                }
              },
            ),
            if (_validationError != null) ...[
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Text(
                  _validationError!,
                  style: OrangeTypography.cardSubtitle.copyWith(
                    color: OrangeColors.error,
                  ),
                ),
              ),
            ],
            if (_saveError != null) ...[
              const SizedBox(height: 12),
              ErrorBanner(userMessageFor(_saveError!)),
            ],
          ],
        ),
        actionsOverflowDirection: VerticalDirection.down,
        actionsOverflowButtonSpacing: 8,
        actions: [
          if (widget.initialGoal != null)
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: OrangeColors.textSecondary,
              ),
              onPressed: _isSaving ? null : () => _saveGoal(null),
              child: const Text('Remove goal'),
            ),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: OrangeColors.textSecondary,
            ),
            onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _isSaving ? null : _onSave,
            child: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: OrangeColors.onAccent,
                    ),
                  )
                : const Text('Save'),
          ),
        ],
      ),
    );
  }
}
