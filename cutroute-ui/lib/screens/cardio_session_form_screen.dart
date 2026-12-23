import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/utils/number_parsing.dart';
import '../core/utils/uuid.dart';
import '../core/widgets/confirm_destructive.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_input.dart';
import '../features/cardio/cardio_logic.dart';
import '../features/cardio/cardio_models.dart';
import '../features/cardio/cardio_providers.dart';
import '../features/cardio/cardio_repository.dart';
import '../features/cardio/cardio_validation.dart';
import '../features/profile/onboarding_widgets.dart';

class CardioSessionFormScreen extends ConsumerStatefulWidget {
  final DateTime? initialDate;

  const CardioSessionFormScreen({super.key, this.initialDate});

  @override
  ConsumerState<CardioSessionFormScreen> createState() =>
      _CardioSessionFormScreenState();
}

class _CardioSessionFormScreenState
    extends ConsumerState<CardioSessionFormScreen> {
  String _draftId = generateUuidV4();
  late final DateTime _initialDate = stripTime(
    widget.initialDate ?? ref.read(cardioClockProvider)(),
  );
  late DateTime _selectedDate = _initialDate;

  CardioType? _activityType;
  CardioIntensity? _intensity;

  final _minutesController = TextEditingController();
  final _distanceController = TextEditingController();
  final _caloriesController = TextEditingController();

  final _minutesFocus = FocusNode();
  final _distanceFocus = FocusNode();
  final _caloriesFocus = FocusNode();
  final _activityKey = GlobalKey();
  final _intensityKey = GlobalKey();

  late final CardioController _cardioController = ref.read(
    cardioControllerProvider.notifier,
  );
  bool _failedCreateNeedsRefresh = false;

  bool _minutesTouched = false;
  bool _distanceTouched = false;
  bool _caloriesTouched = false;
  bool _submitted = false;
  bool _isSaving = false;
  bool _closing = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    // Eagerly capture controller while mounted for pop-time refresh.
    _cardioController;
  }

  @override
  void dispose() {
    _minutesController.dispose();
    _distanceController.dispose();
    _caloriesController.dispose();
    _minutesFocus.dispose();
    _distanceFocus.dispose();
    _caloriesFocus.dispose();
    super.dispose();
  }

  bool get _isDirty =>
      _activityType != null ||
      _intensity != null ||
      _minutesController.text.isNotEmpty ||
      _distanceController.text.isNotEmpty ||
      _caloriesController.text.isNotEmpty ||
      _selectedDate != _initialDate;

  String? get _activityError =>
      (_submitted && _activityType == null) ? 'Choose an activity.' : null;

  String? get _intensityError =>
      (_submitted && _intensity == null) ? 'Choose an intensity.' : null;

  Future<void> _pickDate() async {
    if (_isSaving) return;
    final today = stripTime(ref.read(cardioClockProvider)());
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isAfter(today) ? today : _selectedDate,
      firstDate: recentCardioWindowStart(today),
      lastDate: today,
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = stripTime(picked));
    }
  }

  void _scrollToKey(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (ctx.mounted) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 200),
            alignment: 0.1,
          );
        }
      });
    }
  }

  void _focusFirstInvalidField() {
    if (_activityType == null) {
      _scrollToKey(_activityKey);
      return;
    }
    if (_intensity == null) {
      _scrollToKey(_intensityKey);
      return;
    }
    final FocusNode? targetFocus;
    if (validateCardioMinutes(_minutesController.text) != null) {
      targetFocus = _minutesFocus;
    } else if (validateCardioDistanceKm(_distanceController.text) != null) {
      targetFocus = _distanceFocus;
    } else if (validateCardioCalories(_caloriesController.text) != null) {
      targetFocus = _caloriesFocus;
    } else {
      targetFocus = null;
    }
    if (targetFocus == null) return;

    targetFocus.requestFocus();
    final ctx = targetFocus.context;
    if (ctx != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (ctx.mounted) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 200),
            alignment: 0.15,
          );
        }
      });
    }
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;
    setState(() {
      _submitted = true;
      _saveError = null;
    });

    final hasErrors =
        _activityType == null ||
        _intensity == null ||
        validateCardioMinutes(_minutesController.text) != null ||
        validateCardioDistanceKm(_distanceController.text) != null ||
        validateCardioCalories(_caloriesController.text) != null;
    if (hasErrors) {
      _focusFirstInvalidField();
      return;
    }

    final distText = _distanceController.text.trim();
    final calText = _caloriesController.text.trim();
    final draft = CardioSessionDraft(
      id: _draftId,
      activityType: _activityType!,
      intensity: _intensity!,
      durationMinutes: parseWholeNumber(_minutesController.text)!,
      distanceKm: distText.isEmpty ? null : parseDecimal(distText),
      caloriesBurned: calText.isEmpty ? null : parseWholeNumber(calText),
      date: formatWireDate(_selectedDate),
    );

    final repo = ref.read(cardioRepositoryProvider);
    final controller = _cardioController;

    setState(() => _isSaving = true);
    try {
      await repo.createSession(draft, onIdRotated: (newId) => _draftId = newId);
      _failedCreateNeedsRefresh = false;
      unawaited(controller.refreshSessions());
      if (!mounted) return;
      setState(() => _closing = true);
      context.pop();
    } catch (e) {
      debugPrint('Save cardio session failed: $e');
      if (mounted) {
        _failedCreateNeedsRefresh = true;
        setState(() => _saveError = userMessageFor(e));
      } else {
        unawaited(controller.refreshSessions());
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _onPopInvoked(bool didPop) async {
    if (didPop) {
      if (_failedCreateNeedsRefresh) {
        _failedCreateNeedsRefresh = false;
        unawaited(_cardioController.refreshSessions());
      }
      return;
    }
    if (_isSaving) return;
    final discard = await confirmDestructive(
      context,
      title: 'Discard changes?',
      message: 'Your changes to this session have not been saved.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
    );
    if (!discard || !mounted) return;
    setState(() => _closing = true);
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final today = stripTime(ref.watch(cardioClockProvider)());
    final dayLabel = formatDayLabel(_selectedDate, today);

    final minutesError = (_minutesTouched || _submitted)
        ? validateCardioMinutes(_minutesController.text)
        : null;
    final distanceError = (_distanceTouched || _submitted)
        ? validateCardioDistanceKm(_distanceController.text)
        : null;
    final caloriesError = (_caloriesTouched || _submitted)
        ? validateCardioCalories(_caloriesController.text)
        : null;

    return PopScope<Object?>(
      canPop: _closing || (!_isSaving && !_isDirty),
      onPopInvokedWithResult: (didPop, _) => _onPopInvoked(didPop),
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surfaceContainerLow,
          scrolledUnderElevation: 0,
          elevation: 0,
          title: Text(
            'Log a session',
            style: AppTypography.titleLarge.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.tertiary,
            ),
          ),
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              Text(
                                'Day: $dayLabel',
                                style: AppTypography.titleMedium.copyWith(
                                  color: AppColors.onSurface,
                                ),
                              ),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                  foregroundColor: AppColors.tertiary,
                                  side: const BorderSide(
                                    color: AppColors.outline,
                                  ),
                                ),
                                onPressed: _isSaving ? null : _pickDate,
                                child: const Text('Change day'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          Column(
                            key: _activityKey,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Activity',
                                style: AppTypography.titleMedium.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              for (final type in CardioType.values) ...[
                                ChoiceTile(
                                  label: type.label,
                                  selected: _activityType == type,
                                  accentColor: AppColors.tertiary,
                                  onTap: () =>
                                      setState(() => _activityType = type),
                                ),
                                const SizedBox(height: 8),
                              ],
                              if (_activityError != null)
                                Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    _activityError!,
                                    style: Theme.of(
                                      context,
                                    ).inputDecorationTheme.errorStyle,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Column(
                            key: _intensityKey,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Intensity',
                                style: AppTypography.titleMedium.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              for (final level in CardioIntensity.values) ...[
                                ChoiceTile(
                                  label: level.label,
                                  description: level.description,
                                  selected: _intensity == level,
                                  accentColor: AppColors.tertiary,
                                  onTap: () =>
                                      setState(() => _intensity = level),
                                ),
                                const SizedBox(height: 8),
                              ],
                              if (_intensityError != null)
                                Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    _intensityError!,
                                    style: Theme.of(
                                      context,
                                    ).inputDecorationTheme.errorStyle,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          KineticInput(
                            label: 'Minutes',
                            hintText: '1 to 600',
                            controller: _minutesController,
                            focusNode: _minutesFocus,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.next,
                            errorText: minutesError,
                            onFocusChange: (focused) {
                              if (!focused) {
                                setState(() => _minutesTouched = true);
                              }
                            },
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) => _distanceFocus.requestFocus(),
                          ),
                          const SizedBox(height: 14),
                          KineticInput(
                            label: 'Distance (optional)',
                            hintText: 'km',
                            controller: _distanceController,
                            focusNode: _distanceFocus,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            textInputAction: TextInputAction.next,
                            errorText: distanceError,
                            onFocusChange: (focused) {
                              if (!focused) {
                                setState(() => _distanceTouched = true);
                              }
                            },
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) => _caloriesFocus.requestFocus(),
                          ),
                          const SizedBox(height: 14),
                          KineticInput(
                            label: 'Calories burned (optional)',
                            hintText: 'kcal',
                            controller: _caloriesController,
                            focusNode: _caloriesFocus,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            errorText: caloriesError,
                            onFocusChange: (focused) {
                              if (!focused) {
                                setState(() => _caloriesTouched = true);
                              }
                            },
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) => _handleSave(),
                          ),
                        ],
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: constraints.maxHeight * 0.45,
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_saveError != null) ...[
                            ErrorBanner(_saveError!, onRetry: _handleSave),
                            const SizedBox(height: 10),
                          ],
                          KineticButton(
                            text: 'Save session',
                            variant: KineticButtonVariant.cardio,
                            isLoading: _isSaving,
                            onPressed: _handleSave,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
