import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/widgets/kinetic_input.dart';
import '../features/nutrition/nutrition_providers.dart';
import '../features/profile/onboarding_widgets.dart';
import '../features/profile/profile_models.dart';
import '../features/profile/profile_options.dart';
import '../features/profile/profile_repository.dart';
import '../features/profile/profile_validation.dart';

/// Step 3 of 3: goal, target weight and activity level. All optional.
/// Finish saves them, works out daily targets if ready, and moves on.
class GoalDetailsScreen extends ConsumerStatefulWidget {
  const GoalDetailsScreen({super.key});

  @override
  ConsumerState<GoalDetailsScreen> createState() => _GoalDetailsScreenState();
}

class _GoalDetailsScreenState extends ConsumerState<GoalDetailsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _targetWeightController = TextEditingController();
  ProfileGoal? _goal;
  ProfileActivityLevel? _activity;
  bool _saving = false;
  String? _error;
  bool _errorCanRetry = false;
  Profile? _pendingPlanProfile;
  final Set<String> _savedFields = {};

  @override
  void dispose() {
    _targetWeightController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final targetWeight = parseDecimal(_targetWeightController.text);
    final fields = <String, dynamic>{
      if (_goal != null || _savedFields.contains('goal')) 'goal': _goal?.wire,
      if (targetWeight != null || _savedFields.contains('target_weight_kg'))
        'target_weight_kg': targetWeight,
      if (_activity != null || _savedFields.contains('activity_level'))
        'activity_level': _activity?.wire,
      'onboarding_completed': true,
    };

    final repo = ref.read(profileRepositoryProvider);
    final planController = ref.read(profilePlanControllerProvider.notifier);
    setState(() {
      _saving = true;
      _error = null;
      _errorCanRetry = false;
    });

    final Profile saved;
    try {
      saved = await repo.update(fields);
      if (!mounted) return;
      _syncSavedField('goal', saved.goal);
      _syncSavedField('target_weight_kg', saved.targetWeightKg);
      _syncSavedField('activity_level', saved.activityLevel);
      _pendingPlanProfile = saved;
      ref.invalidate(profileProvider);
      ref.invalidate(nutritionDayControllerProvider);
    } catch (e) {
      debugPrint('Onboarding step 3 save failed: $e');
      if (mounted) {
        setState(() {
          _saving = false;
          _error = userMessageFor(e);
          _errorCanRetry = true;
        });
      }
      return;
    }

    await _handlePostSave(repo, planController, saved);
  }

  void _syncSavedField(String key, Object? value) {
    if (value != null) {
      _savedFields.add(key);
    } else {
      _savedFields.remove(key);
    }
  }

  Future<void> _retry() async {
    final pending = _pendingPlanProfile;
    if (pending == null) {
      await _finish();
      return;
    }
    if (_saving) return;
    final repo = ref.read(profileRepositoryProvider);
    final planController = ref.read(profilePlanControllerProvider.notifier);
    setState(() {
      _saving = true;
      _error = null;
      _errorCanRetry = false;
    });
    await _handlePostSave(repo, planController, pending);
  }

  Future<void> _handlePostSave(
    ProfileRepository repo,
    ProfilePlanController planController,
    Profile saved,
  ) async {
    if (saved.goal == null) {
      if (mounted) {
        setState(() => _saving = false);
        context.go('/today');
      }
      return;
    }

    if (saved.missingPlanDetails.isNotEmpty) {
      if (mounted) {
        setState(() => _saving = false);
        context.go('/daily-targets', extra: saved);
      }
      return;
    }

    try {
      final calculated = await repo.calculatePlan();
      if (!mounted) return;
      _pendingPlanProfile = null;
      planController.recordCalculatedPlan(calculated);
      ref.invalidate(profileProvider);
      ref.invalidate(nutritionDayControllerProvider);
      setState(() => _saving = false);
      context.go('/daily-targets', extra: calculated);
    } catch (e) {
      debugPrint('Onboarding step 3 calculate-plan failed: $e');
      if (!mounted) return;
      final isRefused = e is ApiException && e.statusCode == 422;
      setState(() {
        _saving = false;
        _error = isRefused ? e.userMessage : userMessageFor(e);
        _errorCanRetry = !isRefused;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      step: 3,
      title: 'What is your goal?',
      subtitle:
          'This helps us tailor CutRoute to you. You can change it later.',
      errorMessage: _error,
      onRetry: _errorCanRetry ? _retry : null,
      primaryText: 'Finish',
      onPrimary: _finish,
      saving: _saving,
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('I want to', style: OrangeTypography.rowTitle),
              const SizedBox(height: 8),
              for (final option in goalOptions) ...[
                ChoiceTile(
                  label: option.label,
                  icon: option.icon,
                  selected: _goal == option.goal,
                  onTap: _saving
                      ? null
                      : () => setState(() {
                          _goal = option.goal;
                          _pendingPlanProfile = null;
                        }),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 16),
              KineticInput(
                label: 'Target weight (kg)',
                hintText: 'For example 70',
                controller: _targetWeightController,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => _pendingPlanProfile = null,
                validator: (text) =>
                    validateWeightKg(text, noun: 'target weight'),
              ),
              const SizedBox(height: 24),
              Text('How active are you?', style: OrangeTypography.rowTitle),
              const SizedBox(height: 8),
              for (final option in activityOptions) ...[
                ChoiceTile(
                  label: option.label,
                  description: option.description,
                  selected: _activity == option.level,
                  onTap: _saving
                      ? null
                      : () => setState(() {
                          _activity = option.level;
                          _pendingPlanProfile = null;
                        }),
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
