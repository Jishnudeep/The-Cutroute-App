import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/typography.dart';
import '../core/widgets/kinetic_input.dart';
import '../features/profile/onboarding_widgets.dart';
import '../features/profile/profile_models.dart';
import '../features/profile/profile_repository.dart';
import '../features/profile/profile_validation.dart';

/// Step 3 of 3: goal, target weight and activity level. All optional.
/// Finish saves them and marks onboarding as done.
class GoalDetailsScreen extends ConsumerStatefulWidget {
  const GoalDetailsScreen({super.key});

  @override
  ConsumerState<GoalDetailsScreen> createState() => _GoalDetailsScreenState();
}

class _GoalOption {
  final ProfileGoal goal;
  final String label;
  final IconData icon;
  const _GoalOption(this.goal, this.label, this.icon);
}

class _ActivityOption {
  final ProfileActivityLevel level;
  final String label;
  final String description;
  const _ActivityOption(this.level, this.label, this.description);
}

const _goalOptions = [
  _GoalOption(ProfileGoal.loseFat, 'Lose fat', Icons.local_fire_department),
  _GoalOption(ProfileGoal.loseWeight, 'Lose weight', Icons.trending_down),
  _GoalOption(ProfileGoal.hypertrophy, 'Build muscle', Icons.fitness_center),
  _GoalOption(ProfileGoal.maintenance, 'Stay where I am', Icons.sync_alt),
];

const _activityOptions = [
  _ActivityOption(
    ProfileActivityLevel.sedentary,
    'Not very active',
    'Little or no exercise',
  ),
  _ActivityOption(
    ProfileActivityLevel.lightlyActive,
    'Lightly active',
    'Light exercise 1 to 3 days a week',
  ),
  _ActivityOption(
    ProfileActivityLevel.moderatelyActive,
    'Moderately active',
    'Exercise 3 to 5 days a week',
  ),
  _ActivityOption(
    ProfileActivityLevel.veryActive,
    'Very active',
    'Hard exercise 6 to 7 days a week',
  ),
  _ActivityOption(
    ProfileActivityLevel.athlete,
    'Athlete',
    'Training hard every day, or a physical job',
  ),
];

class _GoalDetailsScreenState extends ConsumerState<GoalDetailsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _targetWeightController = TextEditingController();
  ProfileGoal? _goal;
  ProfileActivityLevel? _activity;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _targetWeightController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final fields = <String, dynamic>{
      'goal': ?_goal?.wire,
      'target_weight_kg': ?parseDecimal(_targetWeightController.text),
      'activity_level': ?_activity?.wire,
      'onboarding_completed': true,
    };

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(profileRepositoryProvider).update(fields);
      if (!mounted) return;
      context.go('/workouts');
    } catch (e) {
      debugPrint('Onboarding step 3 save failed: $e');
      if (mounted) setState(() => _error = userMessageFor(e));
    } finally {
      if (mounted) setState(() => _saving = false);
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
      onRetry: _finish,
      primaryText: 'Finish',
      onPrimary: _finish,
      saving: _saving,
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('I want to', style: AppTypography.labelLarge),
              const SizedBox(height: 8),
              for (final option in _goalOptions) ...[
                ChoiceTile(
                  label: option.label,
                  icon: option.icon,
                  selected: _goal == option.goal,
                  onTap: () => setState(() => _goal = option.goal),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 16),
              KineticInput(
                label: 'Target weight (kg)',
                hintText: 'For example 70',
                controller: _targetWeightController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: (text) =>
                    validateWeightKg(text, noun: 'target weight'),
              ),
              const SizedBox(height: 24),
              Text('How active are you?', style: AppTypography.labelLarge),
              const SizedBox(height: 8),
              for (final option in _activityOptions) ...[
                ChoiceTile(
                  label: option.label,
                  description: option.description,
                  selected: _activity == option.level,
                  onTap: () => setState(() => _activity = option.level),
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
