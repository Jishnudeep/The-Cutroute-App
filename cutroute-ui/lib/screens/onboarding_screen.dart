import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/kinetic_input.dart';
import '../features/profile/onboarding_widgets.dart';
import '../features/profile/profile_models.dart';
import '../features/profile/profile_repository.dart';
import '../features/profile/profile_validation.dart';

/// Step 1 of 3: gender, age, height and weight. Everything is optional;
/// Next saves only what was filled in.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _ageController = TextEditingController();
  final _heightController = TextEditingController();
  final _weightController = TextEditingController();
  Gender? _gender;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _ageController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final fields = <String, dynamic>{
      'gender': ?_gender?.wire,
      'age': ?parseWholeNumber(_ageController.text),
      'height_cm': ?parseDecimal(_heightController.text),
      'weight_kg': ?parseDecimal(_weightController.text),
    };

    if (fields.isEmpty) {
      // Nothing to save; do not make a pointless request.
      context.push('/app-purpose');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(profileRepositoryProvider).update(fields);
      if (!mounted) return;
      ref.invalidate(profileProvider);
      context.push('/app-purpose');
    } catch (e) {
      debugPrint('Onboarding step 1 save failed: $e');
      if (mounted) setState(() => _error = userMessageFor(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      step: 1,
      title: 'Tell us about you',
      subtitle:
          'This helps us tailor CutRoute to you. You can change it later.',
      errorMessage: _error,
      onRetry: _next,
      primaryText: 'Next',
      onPrimary: _next,
      saving: _saving,
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Gender', style: AppTypography.labelLarge),
              const SizedBox(height: 8),
              for (final gender in Gender.values) ...[
                ChoiceTile(
                  label: gender.label,
                  icon: gender == Gender.male ? Icons.male : Icons.female,
                  selected: _gender == gender,
                  onTap: () => setState(() => _gender = gender),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 16),
              KineticInput(
                label: 'Age',
                hintText: 'For example 30',
                controller: _ageController,
                keyboardType: TextInputType.number,
                validator: validateAge,
              ),
              const SizedBox(height: 24),
              KineticInput(
                label: 'Height (cm)',
                hintText: 'For example 175',
                controller: _heightController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: validateHeightCm,
              ),
              const SizedBox(height: 24),
              KineticInput(
                label: 'Weight (kg)',
                hintText: 'For example 72.5',
                controller: _weightController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: validateWeightKg,
              ),
              const SizedBox(height: 16),
              Text(
                'Everything here is optional. You can add it later.',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
