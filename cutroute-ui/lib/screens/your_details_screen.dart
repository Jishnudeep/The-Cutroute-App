import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/confirm_destructive.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_input.dart';
import '../features/nutrition/nutrition_providers.dart';
import '../features/profile/onboarding_widgets.dart';
import '../features/profile/profile_models.dart';
import '../features/profile/profile_options.dart';
import '../features/profile/profile_repository.dart';
import '../features/profile/profile_validation.dart';

/// Lets a signed-in person view and edit their saved body details, goal and
/// activity level. Sends only changed fields and recalculates daily targets
/// when a goal and all required details are present.
class YourDetailsScreen extends ConsumerStatefulWidget {
  const YourDetailsScreen({super.key});

  @override
  ConsumerState<YourDetailsScreen> createState() => _YourDetailsScreenState();
}

class _YourDetailsScreenState extends ConsumerState<YourDetailsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _ageController = TextEditingController();
  final _heightController = TextEditingController();
  final _weightController = TextEditingController();
  final _targetWeightController = TextEditingController();

  final _ageFocus = FocusNode();
  final _heightFocus = FocusNode();
  final _weightFocus = FocusNode();
  final _targetWeightFocus = FocusNode();

  bool _initialized = false;
  late Profile _baseline;
  Gender? _gender;
  ProfileGoal? _goal;
  ProfileActivityLevel? _activity;

  bool _saving = false;
  bool _closing = false;
  bool _needsPlanRetryOnly = false;
  String? _error;
  bool _errorCanRetry = false;

  @override
  void dispose() {
    _ageController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    _targetWeightController.dispose();
    _ageFocus.dispose();
    _heightFocus.dispose();
    _weightFocus.dispose();
    _targetWeightFocus.dispose();
    super.dispose();
  }

  static String _formatNumber(double? value) {
    if (value == null) return '';
    return value == value.truncate()
        ? value.toInt().toString()
        : value.toString();
  }

  void _initFromProfile(Profile profile) {
    if (_initialized) return;
    _initialized = true;
    _baseline = profile;
    _gender = profile.gender;
    _goal = profile.goal;
    _activity = profile.activityLevel;
    _ageController.text = profile.age?.toString() ?? '';
    _heightController.text = _formatNumber(profile.heightCm);
    _weightController.text = _formatNumber(profile.weightKg);
    _targetWeightController.text = _formatNumber(profile.targetWeightKg);
  }

  bool get _isDirty {
    if (!_initialized || _closing) return false;
    if (_gender != _baseline.gender ||
        _goal != _baseline.goal ||
        _activity != _baseline.activityLevel) {
      return true;
    }
    if (_ageController.text.trim() != (_baseline.age?.toString() ?? '')) {
      if (parseWholeNumber(_ageController.text) != _baseline.age ||
          _ageController.text.trim().isNotEmpty) {
        return true;
      }
    }
    if (_isDecimalFieldDirty(_heightController.text, _baseline.heightCm) ||
        _isDecimalFieldDirty(_weightController.text, _baseline.weightKg) ||
        _isDecimalFieldDirty(
          _targetWeightController.text,
          _baseline.targetWeightKg,
        )) {
      return true;
    }
    return false;
  }

  static bool _isDecimalFieldDirty(String raw, double? baseline) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return baseline != null;
    final parsed = parseDecimal(trimmed);
    if (parsed == null) return true;
    return parsed != baseline;
  }

  Map<String, dynamic> _computeChanges() {
    final changes = <String, dynamic>{};
    if (_gender != _baseline.gender) {
      changes['gender'] = _gender?.wire;
    }
    final age = parseWholeNumber(_ageController.text);
    if (age != _baseline.age) {
      changes['age'] = age;
    }
    final height = parseDecimal(_heightController.text);
    if (height != _baseline.heightCm) {
      changes['height_cm'] = height;
    }
    final weight = parseDecimal(_weightController.text);
    if (weight != _baseline.weightKg) {
      changes['weight_kg'] = weight;
    }
    if (_goal != _baseline.goal) {
      changes['goal'] = _goal?.wire;
    }
    final targetWeight = parseDecimal(_targetWeightController.text);
    if (targetWeight != _baseline.targetWeightKg) {
      changes['target_weight_kg'] = targetWeight;
    }
    if (_activity != _baseline.activityLevel) {
      changes['activity_level'] = _activity?.wire;
    }
    return changes;
  }

  void _focusFirstInvalidField() {
    final checks = <(String? Function(), FocusNode)>[
      (() => validateAge(_ageController.text), _ageFocus),
      (() => validateHeightCm(_heightController.text), _heightFocus),
      (() => validateWeightKg(_weightController.text), _weightFocus),
      (
        () => validateWeightKg(
          _targetWeightController.text,
          noun: 'target weight',
        ),
        _targetWeightFocus,
      ),
    ];
    for (final (validator, focusNode) in checks) {
      if (validator() != null) {
        focusNode.requestFocus();
        final ctx = focusNode.context;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 200),
          );
        }
        break;
      }
    }
  }

  void _popResult(Profile? result) {
    _closing = true;
    if (context.canPop()) {
      context.pop(result);
    } else {
      context.go('/profile');
    }
  }

  Future<void> _save() async {
    if (_saving || !_initialized) return;
    if (!(_formKey.currentState?.validate() ?? false)) {
      _focusFirstInvalidField();
      return;
    }

    final changes = _computeChanges();
    if (changes.isEmpty) {
      if (_needsPlanRetryOnly) {
        await _retryCalculatePlanOnly();
        return;
      }
      _popResult(null);
      return;
    }

    final repo = ref.read(profileRepositoryProvider);
    setState(() {
      _saving = true;
      _error = null;
      _errorCanRetry = false;
    });

    Profile saved;
    try {
      saved = await repo.update(changes);
      if (!mounted) return;
      _baseline = saved;
      _needsPlanRetryOnly = false;
      ref.invalidate(profileProvider);
      ref.invalidate(nutritionDayControllerProvider);
    } catch (e) {
      debugPrint('Your details save failed: $e');
      if (mounted) {
        setState(() {
          _saving = false;
          _error = userMessageFor(e);
          _errorCanRetry = true;
        });
      }
      return;
    }

    if (saved.goal == null || saved.missingPlanDetails.isNotEmpty) {
      setState(() => _saving = false);
      _popResult(saved);
      return;
    }

    await _runCalculatePlan(repo);
  }

  Future<void> _retryCalculatePlanOnly() async {
    if (_saving) return;
    final repo = ref.read(profileRepositoryProvider);
    setState(() {
      _saving = true;
      _error = null;
      _errorCanRetry = false;
    });
    await _runCalculatePlan(repo);
  }

  Future<void> _runCalculatePlan(ProfileRepository repo) async {
    try {
      final calculated = await repo.calculatePlan();
      if (!mounted) return;
      _baseline = calculated;
      _needsPlanRetryOnly = false;
      ref.invalidate(profileProvider);
      ref.invalidate(nutritionDayControllerProvider);
      setState(() => _saving = false);
      _popResult(calculated);
    } catch (e) {
      debugPrint('Your details calculate-plan failed: $e');
      if (!mounted) return;
      final isRefused = e is ApiException && e.statusCode == 422;
      setState(() {
        _saving = false;
        _needsPlanRetryOnly = true;
        _error = isRefused
            ? e.userMessage
            : "Your details are saved, but we couldn't work out your daily targets. Try again.";
        _errorCanRetry = !isRefused;
      });
    }
  }

  Future<void> _onPopInvoked(bool didPop) async {
    if (didPop || _saving) return;
    final discard = await confirmDestructive(
      context,
      title: 'Discard changes?',
      message: 'Your changes have not been saved.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
    );
    if (!discard || !mounted) return;
    _popResult(null);
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = _initialized ? null : ref.watch(profileProvider);
    if (profileAsync != null && profileAsync.hasValue) {
      _initFromProfile(profileAsync.requireValue);
    }

    return PopScope<Object?>(
      canPop: _closing || (!_saving && !_isDirty),
      onPopInvokedWithResult: (didPop, _) => _onPopInvoked(didPop),
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surfaceContainerLow,
          scrolledUnderElevation: 0,
          elevation: 0,
          title: Text(
            'Your details',
            style: AppTypography.titleLarge.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: SafeArea(
          child: !_initialized
              ? profileAsync!.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (err, _) {
                    debugPrint('Failed to load profile for details: $err');
                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: ErrorBanner(
                        userMessageFor(err),
                        onRetry: () => ref.invalidate(profileProvider),
                      ),
                    );
                  },
                  data: (profile) {
                    _initFromProfile(profile);
                    return _buildFormBody(context);
                  },
                )
              : _buildFormBody(context),
        ),
      ),
    );
  }

  Widget _buildFormBody(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Gender', style: AppTypography.labelLarge),
                      const SizedBox(height: 8),
                      for (final gender in Gender.values) ...[
                        ChoiceTile(
                          label: gender.label,
                          icon: gender == Gender.male
                              ? Icons.male
                              : Icons.female,
                          selected: _gender == gender,
                          onTap: _saving
                              ? null
                              : () => setState(() => _gender = gender),
                        ),
                        const SizedBox(height: 8),
                      ],
                      const SizedBox(height: 16),
                      KineticInput(
                        label: 'Age',
                        hintText: 'For example 30',
                        controller: _ageController,
                        focusNode: _ageFocus,
                        enabled: !_saving,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.next,
                        validator: validateAge,
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (_) => _heightFocus.requestFocus(),
                      ),
                      const SizedBox(height: 20),
                      KineticInput(
                        label: 'Height (cm)',
                        hintText: 'For example 175',
                        controller: _heightController,
                        focusNode: _heightFocus,
                        enabled: !_saving,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: TextInputAction.next,
                        validator: validateHeightCm,
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (_) => _weightFocus.requestFocus(),
                      ),
                      const SizedBox(height: 20),
                      KineticInput(
                        label: 'Weight (kg)',
                        hintText: 'For example 72.5',
                        controller: _weightController,
                        focusNode: _weightFocus,
                        enabled: !_saving,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: TextInputAction.next,
                        validator: validateWeightKg,
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (_) => _targetWeightFocus.requestFocus(),
                      ),
                      const SizedBox(height: 24),
                      Text('I want to', style: AppTypography.labelLarge),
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
                                  _needsPlanRetryOnly = false;
                                }),
                        ),
                        const SizedBox(height: 8),
                      ],
                      ChoiceTile(
                        label: 'Just tracking, no goal',
                        icon: Icons.insights,
                        selected: _goal == null,
                        onTap: _saving
                            ? null
                            : () => setState(() {
                                _goal = null;
                                _needsPlanRetryOnly = false;
                              }),
                      ),
                      const SizedBox(height: 20),
                      KineticInput(
                        label: 'Target weight (kg)',
                        hintText: 'For example 70',
                        controller: _targetWeightController,
                        focusNode: _targetWeightFocus,
                        enabled: !_saving,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: TextInputAction.done,
                        validator: (text) =>
                            validateWeightKg(text, noun: 'target weight'),
                        onChanged: (_) =>
                            setState(() => _needsPlanRetryOnly = false),
                        onSubmitted: (_) => _save(),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'How active are you?',
                        style: AppTypography.labelLarge,
                      ),
                      const SizedBox(height: 8),
                      for (final option in activityOptions) ...[
                        ChoiceTile(
                          label: option.label,
                          description: option.description,
                          selected: _activity == option.level,
                          onTap: _saving
                              ? null
                              : () => setState(() => _activity = option.level),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.45,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null) ...[
                      ErrorBanner(
                        _error!,
                        onRetry: _errorCanRetry
                            ? (_needsPlanRetryOnly
                                  ? _retryCalculatePlanOnly
                                  : _save)
                            : null,
                      ),
                      const SizedBox(height: 12),
                    ],
                    KineticButton(
                      text: 'Save',
                      isLoading: _saving,
                      onPressed: _save,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
