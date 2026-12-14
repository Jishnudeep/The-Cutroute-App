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
import '../core/widgets/kinetic_card.dart';
import '../core/widgets/kinetic_input.dart';
import '../features/nutrition/meal_repository.dart';
import '../features/nutrition/nutrition_logic.dart';
import '../features/nutrition/nutrition_models.dart';
import '../features/nutrition/nutrition_providers.dart';
import '../features/nutrition/nutrition_validation.dart';

class MealFormScreen extends ConsumerStatefulWidget {
  final MealFormArgs args;

  const MealFormScreen({super.key, required this.args});

  @override
  ConsumerState<MealFormScreen> createState() => _MealFormScreenState();
}

class _MealFormScreenState extends ConsumerState<MealFormScreen> {
  late final String _draftId = generateUuidV4();
  late final DateTime _targetDate = stripTime(widget.args.date);

  final _nameController = TextEditingController();
  final _caloriesController = TextEditingController();
  final _proteinController = TextEditingController();
  final _carbsController = TextEditingController();
  final _fatController = TextEditingController();
  final _fiberController = TextEditingController();

  final _nameFocus = FocusNode();
  final _caloriesFocus = FocusNode();
  final _proteinFocus = FocusNode();
  final _carbsFocus = FocusNode();
  final _fatFocus = FocusNode();
  final _fiberFocus = FocusNode();
  final _mealTypeKey = GlobalKey();

  late final NutritionDayController _dayController = ref.read(
    nutritionDayControllerProvider.notifier,
  );
  Timer? _hintTimer;
  String? _displayedHint;
  bool _failedCreateNeedsRefresh = false;

  MealType? _mealType;
  late MealSource _source;

  late final String _initialName;
  late final String _initialCalories;
  late final String _initialProtein;
  late final String _initialCarbs;
  late final String _initialFat;
  late final String _initialFiber;
  late final MealType? _initialMealType;

  bool _nameTouched = false;
  bool _caloriesTouched = false;
  bool _proteinTouched = false;
  bool _carbsTouched = false;
  bool _fatTouched = false;
  bool _fiberTouched = false;
  bool _submitted = false;
  bool _isSaving = false;
  bool _closing = false;
  String? _saveError;
  List<Meal> _recents = const [];

  bool get _isEdit => widget.args.mode == MealFormMode.edit;

  @override
  void initState() {
    super.initState();
    final now = ref.read(nutritionClockProvider)();
    final existing = widget.args.meal;

    if (widget.args.mode == MealFormMode.add) {
      _mealType = suggestedMealTypeForTime(now);
      _source = MealSource.manual;
      _loadRecents();
    } else if (existing != null) {
      _nameController.text = existing.name;
      _caloriesController.text = existing.calories.toString();
      if (existing.proteinG != null) {
        _proteinController.text = formatMacroGrams(existing.proteinG!);
      }
      if (existing.carbsG != null) {
        _carbsController.text = formatMacroGrams(existing.carbsG!);
      }
      if (existing.fatG != null) {
        _fatController.text = formatMacroGrams(existing.fatG!);
      }
      if (existing.fiberG != null) {
        _fiberController.text = formatMacroGrams(existing.fiberG!);
      }
      _mealType = _isEdit
          ? existing.mealType
          : (existing.mealType ?? suggestedMealTypeForTime(now));
      _source = _isEdit
          ? (existing.source ?? MealSource.manual)
          : MealSource.repeat;
    } else {
      _mealType = suggestedMealTypeForTime(now);
      _source = MealSource.manual;
    }

    _initialName = _nameController.text;
    _initialCalories = _caloriesController.text;
    _initialProtein = _proteinController.text;
    _initialCarbs = _carbsController.text;
    _initialFat = _fatController.text;
    _initialFiber = _fiberController.text;
    _initialMealType = _mealType;
    _displayedHint = _computeHint();
    // Eagerly capture the day controller while mounted so pop-time refresh
    // works even if the form closes before an in-flight save finishes.
    _dayController;
  }

  Future<void> _loadRecents() async {
    try {
      final list = await ref.read(mealRepositoryProvider).recent(limit: 5);
      if (!mounted) return;
      setState(() {
        _recents = list.take(5).toList();
      });
    } catch (e) {
      debugPrint('Failed to load recent meals: $e');
    }
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    _hintTimer = null;
    _nameController.dispose();
    _caloriesController.dispose();
    _proteinController.dispose();
    _carbsController.dispose();
    _fatController.dispose();
    _fiberController.dispose();
    _nameFocus.dispose();
    _caloriesFocus.dispose();
    _proteinFocus.dispose();
    _carbsFocus.dispose();
    _fatFocus.dispose();
    _fiberFocus.dispose();
    super.dispose();
  }

  bool get _isDirty {
    return _nameController.text != _initialName ||
        _caloriesController.text != _initialCalories ||
        _proteinController.text != _initialProtein ||
        _carbsController.text != _initialCarbs ||
        _fatController.text != _initialFat ||
        _fiberController.text != _initialFiber ||
        _mealType != _initialMealType;
  }

  void _applyRecent(Meal meal) {
    setState(() {
      _nameController.text = meal.name;
      _caloriesController.text = meal.calories.toString();
      _proteinController.text = meal.proteinG != null
          ? formatMacroGrams(meal.proteinG!)
          : '';
      _carbsController.text = meal.carbsG != null
          ? formatMacroGrams(meal.carbsG!)
          : '';
      _fatController.text = meal.fatG != null
          ? formatMacroGrams(meal.fatG!)
          : '';
      _fiberController.text = meal.fiberG != null
          ? formatMacroGrams(meal.fiberG!)
          : '';
      if (meal.mealType != null) {
        _mealType = meal.mealType;
      }
      _source = MealSource.repeat;
      _saveError = null;
      _commitHintImmediately();
    });
  }

  String? get _mealTypeError =>
      (_submitted && _mealType == null) ? 'Choose a meal type.' : null;

  String? _computeHint() {
    if (validateMealCalories(_caloriesController.text) != null ||
        validateMealMacro(_proteinController.text, 'protein') != null ||
        validateMealMacro(_carbsController.text, 'carbs') != null ||
        validateMealMacro(_fatController.text, 'fat') != null) {
      return null;
    }
    return macroCalorieMismatchHint(
      calories: parseWholeNumber(_caloriesController.text)!,
      proteinG: parseDecimal(_proteinController.text)!,
      carbsG: parseDecimal(_carbsController.text)!,
      fatG: parseDecimal(_fatController.text)!,
    );
  }

  void _commitHintImmediately() {
    _hintTimer?.cancel();
    _hintTimer = null;
    _displayedHint = _computeHint();
  }

  void _onEnergyOrMacroChanged() {
    final nextHint = _computeHint();
    if (nextHint == null) {
      _hintTimer?.cancel();
      _hintTimer = null;
      setState(() {
        _displayedHint = null;
      });
      return;
    }
    _hintTimer?.cancel();
    _hintTimer = Timer(const Duration(milliseconds: 700), () {
      if (!mounted) return;
      setState(() {
        _displayedHint = _computeHint();
      });
    });
    setState(() {});
  }

  void _focusFirstInvalidField() {
    if (_mealType == null) {
      final ctx = _mealTypeKey.currentContext;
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
      return;
    }

    final FocusNode? targetFocus;
    if (validateMealName(_nameController.text) != null) {
      targetFocus = _nameFocus;
    } else if (validateMealCalories(_caloriesController.text) != null) {
      targetFocus = _caloriesFocus;
    } else if (validateMealMacro(_proteinController.text, 'protein') != null) {
      targetFocus = _proteinFocus;
    } else if (validateMealMacro(_carbsController.text, 'carbs') != null) {
      targetFocus = _carbsFocus;
    } else if (validateMealMacro(_fatController.text, 'fat') != null) {
      targetFocus = _fatFocus;
    } else if (validateMealFiber(_fiberController.text) != null) {
      targetFocus = _fiberFocus;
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
      _commitHintImmediately();
    });

    final hasErrors =
        _mealType == null ||
        validateMealName(_nameController.text) != null ||
        validateMealCalories(_caloriesController.text) != null ||
        validateMealMacro(_proteinController.text, 'protein') != null ||
        validateMealMacro(_carbsController.text, 'carbs') != null ||
        validateMealMacro(_fatController.text, 'fat') != null ||
        validateMealFiber(_fiberController.text) != null;
    if (hasErrors) {
      _focusFirstInvalidField();
      return;
    }

    final fiberText = _fiberController.text.trim();
    final draft = MealDraft(
      id: _isEdit ? widget.args.meal!.id : _draftId,
      name: _nameController.text,
      calories: parseWholeNumber(_caloriesController.text)!,
      proteinG: parseDecimal(_proteinController.text)!,
      carbsG: parseDecimal(_carbsController.text)!,
      fatG: parseDecimal(_fatController.text)!,
      fiberG: fiberText.isEmpty ? null : parseDecimal(fiberText),
      mealType: _mealType!,
      date: formatWireDate(_targetDate),
      source: _source,
    );

    final repo = ref.read(mealRepositoryProvider);
    final dayController = _dayController;

    if (_isEdit) {
      final original = widget.args.meal!;
      final patch = draft.toUpdateJson(original);
      if (patch.isEmpty) {
        setState(() => _closing = true);
        context.pop();
        return;
      }

      setState(() => _isSaving = true);
      try {
        await repo.update(original.id, patch);
        unawaited(dayController.refreshForDate(_targetDate));
        if (!mounted) return;
        setState(() => _closing = true);
        context.pop();
      } on ApiException catch (e) {
        if (e.statusCode == 404) {
          unawaited(dayController.refreshForDate(_targetDate));
          if (!mounted) return;
          final messenger = ScaffoldMessenger.maybeOf(context);
          setState(() => _closing = true);
          context.pop();
          messenger?.hideCurrentSnackBar();
          messenger?.showSnackBar(
            const SnackBar(content: Text('This meal was deleted.')),
          );
          return;
        }
        if (mounted) {
          setState(() => _saveError = userMessageFor(e));
        }
      } catch (e) {
        if (mounted) {
          setState(() => _saveError = userMessageFor(e));
        }
      } finally {
        if (mounted) {
          setState(() => _isSaving = false);
        }
      }
      return;
    }

    setState(() => _isSaving = true);
    try {
      await repo.create(draft);
      _failedCreateNeedsRefresh = false;
      unawaited(dayController.refreshForDate(_targetDate));
      if (!mounted) return;
      setState(() => _closing = true);
      context.pop();
    } catch (e) {
      debugPrint('Save meal failed: $e');
      if (mounted) {
        _failedCreateNeedsRefresh = true;
        setState(() => _saveError = userMessageFor(e));
      } else {
        unawaited(dayController.refreshForDate(_targetDate));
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
        unawaited(_dayController.refreshForDate(_targetDate));
      }
      return;
    }
    if (_isSaving) return;
    final discard = await confirmDestructive(
      context,
      title: 'Discard changes?',
      message: 'Your changes to this meal have not been saved.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
    );
    if (!discard || !mounted) return;
    setState(() => _closing = true);
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final today = stripTime(ref.watch(nutritionClockProvider)());
    final dayLabel = formatDayLabel(_targetDate, today);
    final showRecents =
        !_isEdit && _nameController.text.trim().isEmpty && _recents.isNotEmpty;
    final hint = _displayedHint;

    final nameError = (_nameTouched || _submitted)
        ? validateMealName(_nameController.text)
        : null;
    final caloriesError = (_caloriesTouched || _submitted)
        ? validateMealCalories(_caloriesController.text)
        : null;
    final proteinError = (_proteinTouched || _submitted)
        ? validateMealMacro(_proteinController.text, 'protein')
        : null;
    final carbsError = (_carbsTouched || _submitted)
        ? validateMealMacro(_carbsController.text, 'carbs')
        : null;
    final fatError = (_fatTouched || _submitted)
        ? validateMealMacro(_fatController.text, 'fat')
        : null;
    final fiberError = (_fiberTouched || _submitted)
        ? validateMealFiber(_fiberController.text)
        : null;

    return PopScope<Object?>(
      canPop: _closing || !_isDirty,
      onPopInvokedWithResult: (didPop, _) => _onPopInvoked(didPop),
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surfaceContainerLow,
          scrolledUnderElevation: 0,
          elevation: 0,
          title: Text(
            _isEdit ? 'Edit meal' : 'Add meal',
            style: AppTypography.titleLarge.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.secondary,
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
                          Text(
                            'For $dayLabel',
                            style: AppTypography.titleMedium.copyWith(
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (showRecents) ...[
                            Text(
                              'Recent meals',
                              style: AppTypography.labelLarge.copyWith(
                                color: AppColors.onSurface,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final recent in _recents)
                                  ActionChip(
                                    label: Text(
                                      '${recent.name} (${formatCommaInt(recent.calories)} kcal)',
                                    ),
                                    backgroundColor:
                                        AppColors.surfaceContainerHigh,
                                    side: const BorderSide(
                                      color: AppColors.outline,
                                    ),
                                    onPressed: () => _applyRecent(recent),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 20),
                          ],
                          Column(
                            key: _mealTypeKey,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Meal type',
                                style: AppTypography.labelSmall.copyWith(
                                  color: AppColors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final type in MealType.values)
                                    _MealTypeChip(
                                      type: type,
                                      selected: _mealType == type,
                                      onTap: () =>
                                          setState(() => _mealType = type),
                                    ),
                                ],
                              ),
                              if (_mealTypeError != null) ...[
                                const SizedBox(height: 6),
                                Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    _mealTypeError!,
                                    style: Theme.of(
                                      context,
                                    ).inputDecorationTheme.errorStyle,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 16),
                          KineticInput(
                            label: 'What did you eat?',
                            hintText: 'e.g., Chicken bowl',
                            controller: _nameController,
                            focusNode: _nameFocus,
                            textInputAction: TextInputAction.next,
                            errorText: nameError,
                            onFocusChange: (focused) {
                              if (!focused) {
                                setState(() => _nameTouched = true);
                              }
                            },
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) => _caloriesFocus.requestFocus(),
                          ),
                          const SizedBox(height: 14),
                          KineticInput(
                            label: 'Calories',
                            hintText: 'kcal',
                            controller: _caloriesController,
                            focusNode: _caloriesFocus,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.next,
                            errorText: caloriesError,
                            onFocusChange: (focused) {
                              if (!focused) {
                                setState(() {
                                  _caloriesTouched = true;
                                  _commitHintImmediately();
                                });
                              }
                            },
                            onChanged: (_) => _onEnergyOrMacroChanged(),
                            onSubmitted: (_) => _proteinFocus.requestFocus(),
                          ),
                          const SizedBox(height: 14),
                          KineticInput(
                            label: 'Protein',
                            hintText: 'g',
                            controller: _proteinController,
                            focusNode: _proteinFocus,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            textInputAction: TextInputAction.next,
                            errorText: proteinError,
                            onFocusChange: (focused) {
                              if (!focused) {
                                setState(() {
                                  _proteinTouched = true;
                                  _commitHintImmediately();
                                });
                              }
                            },
                            onChanged: (_) => _onEnergyOrMacroChanged(),
                            onSubmitted: (_) => _carbsFocus.requestFocus(),
                          ),
                          const SizedBox(height: 14),
                          KineticInput(
                            label: 'Carbs',
                            hintText: 'g',
                            controller: _carbsController,
                            focusNode: _carbsFocus,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            textInputAction: TextInputAction.next,
                            errorText: carbsError,
                            onFocusChange: (focused) {
                              if (!focused) {
                                setState(() {
                                  _carbsTouched = true;
                                  _commitHintImmediately();
                                });
                              }
                            },
                            onChanged: (_) => _onEnergyOrMacroChanged(),
                            onSubmitted: (_) => _fatFocus.requestFocus(),
                          ),
                          const SizedBox(height: 14),
                          KineticInput(
                            label: 'Fat',
                            hintText: 'g',
                            controller: _fatController,
                            focusNode: _fatFocus,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            textInputAction: TextInputAction.next,
                            errorText: fatError,
                            onFocusChange: (focused) {
                              if (!focused) {
                                setState(() {
                                  _fatTouched = true;
                                  _commitHintImmediately();
                                });
                              }
                            },
                            onChanged: (_) => _onEnergyOrMacroChanged(),
                            onSubmitted: (_) => _fiberFocus.requestFocus(),
                          ),
                          const SizedBox(height: 14),
                          KineticInput(
                            label: 'Fiber (optional)',
                            hintText: 'g',
                            controller: _fiberController,
                            focusNode: _fiberFocus,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            textInputAction: TextInputAction.done,
                            errorText: fiberError,
                            onFocusChange: (focused) {
                              if (!focused) {
                                setState(() => _fiberTouched = true);
                              }
                            },
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) => _handleSave(),
                          ),
                          if (hint != null) ...[
                            const SizedBox(height: 16),
                            Semantics(
                              liveRegion: true,
                              child: KineticCard(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: AppColors.secondary.withValues(
                                      alpha: 0.6,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.info_outline,
                                      color: AppColors.secondary,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        hint,
                                        style: AppTypography.bodyMedium
                                            .copyWith(
                                              color: AppColors.onSurface,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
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
                            text: 'Save meal',
                            variant: KineticButtonVariant.nutrition,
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

class _MealTypeChip extends StatelessWidget {
  final MealType type;
  final bool selected;
  final VoidCallback onTap;

  const _MealTypeChip({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: Key('meal-type-${type.wire}'),
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: type.formLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected
            ? AppColors.secondaryContainer
            : AppColors.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? AppColors.secondary : AppColors.outline,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected) ...[
                    const Icon(
                      Icons.check,
                      size: 18,
                      color: AppColors.secondary,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    type.formLabel,
                    style: AppTypography.bodyMedium.copyWith(
                      color: selected
                          ? AppColors.secondary
                          : AppColors.onSurface,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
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
