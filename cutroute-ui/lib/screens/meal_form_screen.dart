import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/utils/code_point_limit_formatter.dart';
import '../core/utils/number_parsing.dart';
import '../core/utils/uuid.dart';
import '../core/widgets/confirm_destructive.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_card.dart';
import '../core/widgets/kinetic_input.dart';
import '../features/nutrition/meal_estimate_sources.dart';
import '../features/nutrition/meal_image_picker.dart';
import '../features/nutrition/meal_photo_draft_store.dart';
import '../features/nutrition/meal_repository.dart';
import '../features/nutrition/nutrition_logic.dart';
import '../features/nutrition/nutrition_models.dart';
import '../features/nutrition/nutrition_providers.dart';
import '../features/nutrition/nutrition_validation.dart';
import '../features/nutrition/photo_consent_store.dart';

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
  final _photoDetailsController = TextEditingController();
  final _caloriesController = TextEditingController();
  final _proteinController = TextEditingController();
  final _carbsController = TextEditingController();
  final _fatController = TextEditingController();
  final _fiberController = TextEditingController();

  final _nameFocus = FocusNode();
  final _photoDetailsFocus = FocusNode();
  final _caloriesFocus = FocusNode();
  final _proteinFocus = FocusNode();
  final _carbsFocus = FocusNode();
  final _fatFocus = FocusNode();
  final _fiberFocus = FocusNode();
  final _mealTypeKey = GlobalKey();
  final _pendingPhotoKey = GlobalKey();
  final _estimateFeedbackKey = GlobalKey();
  final _scrollController = ScrollController();

  late final NutritionDayController _dayController = ref.read(
    nutritionDayControllerProvider.notifier,
  );
  late final MealPhotoDraftStore _draftStore = ref.read(
    mealPhotoDraftStoreProvider,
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

  bool _isEstimating = false;
  bool _isPickingPhoto = false;
  int _estimateSeq = 0;
  CancelToken? _estimateCancelToken;
  String? _estimateError;
  MealEstimate? _appliedEstimate;
  String? _autoFilledEstimateName;
  Uint8List? _pendingPhotoBytes;
  String? _pendingPhotoMimeType;

  bool get _isEdit => widget.args.mode == MealFormMode.edit;
  bool get _canEstimate => widget.args.mode == MealFormMode.add;
  bool get _hasPendingPhoto =>
      _pendingPhotoBytes != null && _pendingPhotoMimeType != null;
  bool get _estimateBusy => _isEstimating || _isPickingPhoto || _isSaving;
  bool get _isAndroidDevice =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    final now = ref.read(nutritionClockProvider)();
    final existing = widget.args.meal;
    final restoredDraft = widget.args.draft;

    if (widget.args.mode == MealFormMode.add && restoredDraft != null) {
      _nameController.text = restoredDraft.name;
      _photoDetailsController.text = truncateCodePoints(
        restoredDraft.details,
        MealLimits.estimateTextMaxLength,
      );
      _caloriesController.text = restoredDraft.calories;
      _proteinController.text = restoredDraft.protein;
      _carbsController.text = restoredDraft.carbs;
      _fatController.text = restoredDraft.fat;
      _fiberController.text = restoredDraft.fiber;
      _mealType =
          restoredDraft.mealType ??
          widget.args.presetMealType ??
          suggestedMealTypeForTime(now);
      _source = restoredDraft.source;
      _initialName = '';
      _initialCalories = '';
      _initialProtein = '';
      _initialCarbs = '';
      _initialFat = '';
      _initialFiber = '';
      _initialMealType = _mealType;
      _loadRecents();
      final lostPhoto = widget.args.lostPhoto;
      if (lostPhoto != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(_recoverLostPhoto(lostPhoto));
        });
      }
    } else if (widget.args.mode == MealFormMode.add) {
      _mealType = widget.args.presetMealType ?? suggestedMealTypeForTime(now);
      _source = MealSource.manual;
      _initialName = _nameController.text;
      _initialCalories = _caloriesController.text;
      _initialProtein = _proteinController.text;
      _initialCarbs = _carbsController.text;
      _initialFat = _fatController.text;
      _initialFiber = _fiberController.text;
      _initialMealType = _mealType;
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
          : (widget.args.presetMealType ??
                existing.mealType ??
                suggestedMealTypeForTime(now));
      _source = _isEdit
          ? (existing.source ?? MealSource.manual)
          : MealSource.repeat;
      _initialName = _nameController.text;
      _initialCalories = _caloriesController.text;
      _initialProtein = _proteinController.text;
      _initialCarbs = _carbsController.text;
      _initialFat = _fatController.text;
      _initialFiber = _fiberController.text;
      _initialMealType = _mealType;
    } else {
      _mealType = suggestedMealTypeForTime(now);
      _source = MealSource.manual;
      _initialName = _nameController.text;
      _initialCalories = _caloriesController.text;
      _initialProtein = _proteinController.text;
      _initialCarbs = _carbsController.text;
      _initialFat = _fatController.text;
      _initialFiber = _fiberController.text;
      _initialMealType = _mealType;
    }

    _displayedHint = _computeHint();
    // Eagerly capture the day controller and draft store while mounted so
    // pop-time refresh and dispose cleanup never touch ref after dispose.
    _dayController;
    _draftStore;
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
    if (_canEstimate && _isAndroidDevice) {
      unawaited(_clearDraftSafely(_draftStore));
    }
    _estimateSeq++;
    _estimateCancelToken?.cancel();
    _estimateCancelToken = null;
    _hintTimer?.cancel();
    _hintTimer = null;
    _scrollController.dispose();
    _nameController.dispose();
    _photoDetailsController.dispose();
    _caloriesController.dispose();
    _proteinController.dispose();
    _carbsController.dispose();
    _fatController.dispose();
    _fiberController.dispose();
    _nameFocus.dispose();
    _photoDetailsFocus.dispose();
    _caloriesFocus.dispose();
    _proteinFocus.dispose();
    _carbsFocus.dispose();
    _fatFocus.dispose();
    _fiberFocus.dispose();
    super.dispose();
  }

  bool get _isDirty {
    return _hasPendingPhoto ||
        _nameController.text != _initialName ||
        _caloriesController.text != _initialCalories ||
        _proteinController.text != _initialProtein ||
        _carbsController.text != _initialCarbs ||
        _fatController.text != _initialFat ||
        _fiberController.text != _initialFiber ||
        _mealType != _initialMealType;
  }

  void _applyRecent(Meal meal) {
    _cancelEstimate();
    setState(() {
      _pendingPhotoBytes = null;
      _pendingPhotoMimeType = null;
      _photoDetailsController.clear();
      _nameController.text = meal.name;
      _autoFilledEstimateName = null;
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
      _appliedEstimate = null;
      _estimateError = null;
      _saveError = null;
      _commitHintImmediately();
    });
  }

  bool get _hasAnyNumericValue =>
      _caloriesController.text.trim().isNotEmpty ||
      _proteinController.text.trim().isNotEmpty ||
      _carbsController.text.trim().isNotEmpty ||
      _fatController.text.trim().isNotEmpty;

  void _cancelEstimate() {
    _estimateSeq++;
    _estimateCancelToken?.cancel();
    _estimateCancelToken = null;
    setState(() {
      _isEstimating = false;
    });
  }

  Future<bool> _showPhotoConsentDialog() async {
    final accepted = await showOrangeDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Photos are sent to Google'),
        content: Text(
          "To estimate calories, CutRoute sends your photo and any details "
          "you add to Google's Gemini service, which uses Google Search to "
          "look up nutrition figures. Google may keep them, use them to "
          "improve its products, and have people review them. Leave out faces "
          "and anything private. CutRoute does not keep the photo.",
          style: OrangeTypography.bodyMuted.copyWith(color: OrangeColors.text),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: OrangeColors.textSecondary,
            ),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    return accepted == true;
  }

  Future<bool> _showReplaceNumbersDialog() async {
    final replace = await showOrangeDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Replace your numbers with the estimate?'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: OrangeColors.textSecondary,
            ),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep mine'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    return replace == true;
  }

  Future<bool> _ensurePhotoConsent(PhotoConsentStore consentStore) async {
    var hasConsent = false;
    try {
      hasConsent = await consentStore.hasAccepted();
    } catch (e) {
      debugPrint('Failed to check photo consent: ${e.runtimeType}');
      hasConsent = false;
    }
    if (!mounted || _isSaving) return false;
    if (hasConsent) return true;
    final agreed = await _showPhotoConsentDialog();
    if (!agreed || !mounted || _isSaving) return false;
    try {
      await consentStore.markAccepted();
    } catch (e) {
      debugPrint('Failed to save photo consent: ${e.runtimeType}');
    }
    return mounted && !_isSaving;
  }

  Future<void> _writeDraftSafely(MealPhotoDraftStore draftStore) async {
    try {
      final now = ref.read(nutritionClockProvider)();
      await draftStore.write(
        MealPhotoDraft(
          date: _targetDate,
          mealType: _mealType,
          name: _nameController.text,
          calories: _caloriesController.text,
          protein: _proteinController.text,
          carbs: _carbsController.text,
          fat: _fatController.text,
          fiber: _fiberController.text,
          details: _photoDetailsController.text,
          source: _source,
          savedAt: now,
        ),
      );
    } catch (e) {
      debugPrint('Failed to store meal photo draft: ${e.runtimeType}');
    }
  }

  Future<void> _clearDraftSafely(MealPhotoDraftStore draftStore) async {
    try {
      await draftStore.clear();
    } catch (e) {
      debugPrint('Failed to clear meal photo draft: ${e.runtimeType}');
    }
  }

  void _stagePickedPhoto(PickedMealImage picked) {
    final bytes = picked.bytes;
    if (bytes.length > maxUploadImageBytes) {
      setState(() {
        _estimateError = 'That photo is too large. Try another one.';
      });
      _scrollEstimateFeedbackIntoView();
      return;
    }
    final mimeType = detectImageMimeType(bytes);
    if (mimeType == null) {
      setState(() {
        _estimateError =
            "That kind of picture isn't supported. Try another one.";
      });
      _scrollEstimateFeedbackIntoView();
      return;
    }

    setState(() {
      if (_photoDetailsController.text.isEmpty) {
        final isAutoFilledName =
            _autoFilledEstimateName != null &&
            _nameController.text == _autoFilledEstimateName;
        if (!isAutoFilledName) {
          final typedName = _nameController.text.trim();
          if (typedName.isNotEmpty) {
            _photoDetailsController.text = truncateCodePoints(
              typedName,
              MealLimits.estimateTextMaxLength,
            );
          }
        }
      }
      _pendingPhotoBytes = bytes;
      _pendingPhotoMimeType = mimeType;
      _estimateError = null;
    });
    _scrollKeyIntoView(_pendingPhotoKey);
  }

  void _removePendingPhoto() {
    _cancelEstimate();
    setState(() {
      _pendingPhotoBytes = null;
      _pendingPhotoMimeType = null;
      _photoDetailsController.clear();
      _estimateError = null;
    });
  }

  Future<void> _estimateFromPendingPhoto() async {
    if (_estimateBusy || !_hasPendingPhoto) return;
    final trimmed = _photoDetailsController.text.trim();
    await _runEstimate(
      text: trimmed.isEmpty ? null : trimmed,
      imageBytes: _pendingPhotoBytes,
      mimeType: _pendingPhotoMimeType,
    );
  }

  Future<void> _recoverLostPhoto(PickedMealImage lostPhoto) async {
    if (_estimateBusy) return;
    setState(() {
      _isPickingPhoto = true;
      _estimateError = null;
    });
    try {
      final consentStore = ref.read(photoConsentStoreProvider);
      if (!await _ensurePhotoConsent(consentStore)) return;
      _stagePickedPhoto(lostPhoto);
    } finally {
      if (mounted) {
        setState(() => _isPickingPhoto = false);
      }
    }
  }

  Future<void> _estimateFromPhoto(MealImageSource source) async {
    if (_estimateBusy) return;
    setState(() {
      _isPickingPhoto = true;
      _estimateError = null;
    });

    try {
      final consentStore = ref.read(photoConsentStoreProvider);
      final picker = ref.read(mealImagePickerProvider);
      final draftStore = _draftStore;

      if (!await _ensurePhotoConsent(consentStore)) return;

      if (_isAndroidDevice) {
        await _writeDraftSafely(draftStore);
      }

      final PickedMealImage? picked;
      try {
        picked = await picker.pick(source);
      } on CameraPermissionDeniedException {
        if (mounted) {
          setState(() {
            _estimateError =
                "CutRoute can't use the camera. Allow it in your phone's settings, or choose a photo.";
          });
          _scrollEstimateFeedbackIntoView();
        }
        return;
      } catch (e) {
        debugPrint('Image picker failed: ${e.runtimeType}');
        if (mounted) {
          setState(() {
            _estimateError = "Couldn't open that photo. Try another one.";
          });
          _scrollEstimateFeedbackIntoView();
        }
        return;
      } finally {
        if (_isAndroidDevice) {
          await _clearDraftSafely(draftStore);
        }
      }
      if (picked == null || !mounted || _isSaving) return;

      _stagePickedPhoto(picked);
    } finally {
      if (mounted) {
        setState(() => _isPickingPhoto = false);
      }
    }
  }

  Future<void> _estimateFromDescription() async {
    if (_estimateBusy) return;
    final trimmed = _nameController.text.trim();
    if (trimmed.isEmpty) return;
    await _runEstimate(text: trimmed);
  }

  Future<void> _runEstimate({
    String? text,
    Uint8List? imageBytes,
    String? mimeType,
  }) async {
    final seq = ++_estimateSeq;
    final cancelToken = CancelToken();
    _estimateCancelToken = cancelToken;
    final repo = ref.read(mealRepositoryProvider);

    setState(() {
      _isEstimating = true;
      _estimateError = null;
    });
    _scrollEstimateFeedbackIntoView();

    final MealEstimate estimate;
    try {
      estimate = await repo.estimate(
        text: text,
        imageBytes: imageBytes,
        mimeType: mimeType,
        cancelToken: cancelToken,
      );
    } catch (e) {
      if (!mounted || seq != _estimateSeq || cancelToken.isCancelled) {
        return;
      }
      debugPrint('Meal estimate failed: ${e.runtimeType}');
      setState(() {
        _isEstimating = false;
        _estimateCancelToken = null;
        _estimateError = estimateErrorMessage(e);
      });
      _scrollEstimateFeedbackIntoView();
      return;
    }

    if (!mounted || seq != _estimateSeq || _isSaving) return;
    setState(() {
      _isEstimating = false;
      _estimateCancelToken = null;
    });

    if (_hasAnyNumericValue) {
      final replace = await _showReplaceNumbersDialog();
      if (!mounted || seq != _estimateSeq || _isSaving || !replace) return;
    }

    setState(() {
      final shouldReplaceName =
          _nameController.text.trim().isEmpty ||
          (_autoFilledEstimateName != null &&
              _nameController.text == _autoFilledEstimateName);
      if (shouldReplaceName) {
        final suggested = formatEstimatedMealName(
          estimate.dishes.map((d) => d.name).toList(),
        );
        if (suggested.isNotEmpty) {
          _nameController.text = suggested;
          _autoFilledEstimateName = suggested;
        }
      }
      _caloriesController.text = estimate.total.calories.toString();
      _proteinController.text = formatMacroGrams(estimate.total.proteinG);
      _carbsController.text = formatMacroGrams(estimate.total.carbsG);
      _fatController.text = formatMacroGrams(estimate.total.fatG);
      _source = estimate.source;
      _appliedEstimate = estimate;
      _estimateError = null;
      _commitHintImmediately();
    });
    _scrollEstimateFeedbackIntoView();
  }

  void _scrollEstimateFeedbackIntoView() =>
      _scrollKeyIntoView(_estimateFeedbackKey);

  void _scrollKeyIntoView(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = key.currentContext;
      if (ctx == null || !ctx.mounted) return;
      final renderObject = ctx.findRenderObject();
      if (renderObject == null || !renderObject.attached) return;
      if (!_scrollController.hasClients) return;

      final viewport = RenderAbstractViewport.maybeOf(renderObject);
      if (viewport == null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 200),
          alignment: 0.0,
        );
        return;
      }
      final position = _scrollController.position;
      final revealTop = viewport.getOffsetToReveal(renderObject, 0.0).offset;
      final revealBottom = viewport.getOffsetToReveal(renderObject, 1.0).offset;
      final pixels = position.pixels;

      final double target;
      if (revealBottom > revealTop) {
        if (pixels >= revealTop - 1 && pixels <= revealTop + 1) return;
        target = revealTop;
      } else if (pixels < revealBottom - 1) {
        target = revealBottom;
      } else if (pixels > revealTop + 1) {
        target = revealTop;
      } else {
        return;
      }
      final clamped = target.clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      _scrollController.animateTo(
        clamped,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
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

    _cancelEstimate();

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
    final forDayLabel = formatForDayLabel(_targetDate, today);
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
        appBar: AppBar(
          scrolledUnderElevation: 0,
          title: Text(
            _isEdit ? 'Edit meal' : 'Add meal',
            style: OrangeTypography.screenTitle,
          ),
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      controller: _scrollController,
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            forDayLabel,
                            style: OrangeTypography.cardTitle.copyWith(
                              color: OrangeColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (showRecents) ...[
                            Text(
                              'Recent meals',
                              style: OrangeTypography.cardTitle,
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final recent in _recents)
                                  ActionChip(
                                    label: Builder(
                                      builder: (chipContext) => DefaultTextStyle(
                                        style: DefaultTextStyle.of(
                                          chipContext,
                                        ).style,
                                        child: Text(
                                          '${recent.name} (${formatCommaInt(recent.calories)} kcal)',
                                        ),
                                      ),
                                    ),
                                    backgroundColor: OrangeColors.card,
                                    side: const BorderSide(
                                      color: OrangeColors.outline,
                                    ),
                                    labelStyle: OrangeTypography.chip.copyWith(
                                      color: OrangeColors.text,
                                    ),
                                    onPressed: _isSaving
                                        ? null
                                        : () => _applyRecent(recent),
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
                                style: OrangeTypography.cardSubtitle,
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
                            onChanged: (_) {
                              if (_autoFilledEstimateName != null &&
                                  _nameController.text !=
                                      _autoFilledEstimateName) {
                                _autoFilledEstimateName = null;
                              }
                              setState(() {});
                            },
                            onSubmitted: (_) => _caloriesFocus.requestFocus(),
                          ),
                          if (_canEstimate) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              children: [
                                if (!_hasPendingPhoto)
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(48, 48),
                                      foregroundColor: OrangeColors.text,
                                      foregroundBuilder: roomForWrappedLabel,
                                      side: const BorderSide(
                                        color: OrangeColors.outline,
                                      ),
                                    ),
                                    onPressed:
                                        (!_estimateBusy &&
                                            _nameController.text
                                                .trim()
                                                .isNotEmpty)
                                        ? _estimateFromDescription
                                        : null,
                                    icon: const Icon(
                                      Icons.auto_awesome_outlined,
                                    ),
                                    label: const Text(
                                      'Estimate from this description',
                                    ),
                                  ),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                    foregroundColor: OrangeColors.text,
                                    foregroundBuilder: roomForWrappedLabel,
                                    side: const BorderSide(
                                      color: OrangeColors.outline,
                                    ),
                                  ),
                                  onPressed: _estimateBusy
                                      ? null
                                      : () => _estimateFromPhoto(
                                          MealImageSource.camera,
                                        ),
                                  icon: const Icon(Icons.photo_camera_outlined),
                                  label: Text(
                                    _hasPendingPhoto
                                        ? 'Retake photo'
                                        : 'Take a photo',
                                  ),
                                ),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                    foregroundColor: OrangeColors.text,
                                    foregroundBuilder: roomForWrappedLabel,
                                    side: const BorderSide(
                                      color: OrangeColors.outline,
                                    ),
                                  ),
                                  onPressed: _estimateBusy
                                      ? null
                                      : () => _estimateFromPhoto(
                                          MealImageSource.gallery,
                                        ),
                                  icon: const Icon(
                                    Icons.photo_library_outlined,
                                  ),
                                  label: Text(
                                    _hasPendingPhoto
                                        ? 'Choose another photo'
                                        : 'Choose a photo',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Your description, photo and details are sent to Google '
                              'for the estimate, which uses Google Search.',
                              style: OrangeTypography.cardSubtitle,
                            ),
                            if (_hasPendingPhoto) ...[
                              const SizedBox(height: 12),
                              KeyedSubtree(
                                key: _pendingPhotoKey,
                                child: _PendingPhotoCard(
                                  bytes: _pendingPhotoBytes!,
                                  detailsController: _photoDetailsController,
                                  detailsFocus: _photoDetailsFocus,
                                  controlsDisabled: _estimateBusy,
                                  removeDisabled: _isSaving || _isPickingPhoto,
                                  onEstimate: _estimateFromPendingPhoto,
                                  onRemove: _removePendingPhoto,
                                ),
                              ),
                            ],
                            KeyedSubtree(
                              key: _estimateFeedbackKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (_isEstimating) ...[
                                    const SizedBox(height: 12),
                                    KineticCard(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 10,
                                      ),
                                      child: Wrap(
                                        alignment: WrapAlignment.spaceBetween,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        spacing: 12,
                                        runSpacing: 4,
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                      color:
                                                          OrangeColors.accent,
                                                    ),
                                              ),
                                              const SizedBox(width: 10),
                                              Text(
                                                'Estimating...',
                                                style:
                                                    OrangeTypography.bodyMuted,
                                              ),
                                            ],
                                          ),
                                          TextButton(
                                            style: TextButton.styleFrom(
                                              minimumSize: const Size(48, 48),
                                            ),
                                            onPressed: _cancelEstimate,
                                            child: const Text('Cancel'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  if (_estimateError != null) ...[
                                    const SizedBox(height: 12),
                                    ErrorBanner(_estimateError!),
                                  ],
                                  if (_appliedEstimate != null) ...[
                                    const SizedBox(height: 12),
                                    _EstimateSummaryCard(
                                      estimate: _appliedEstimate!,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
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
                                  color: OrangeColors.card,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: OrangeColors.outline,
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.info_outline,
                                      color: OrangeColors.accent,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        hint,
                                        style: OrangeTypography.bodyMuted
                                            .copyWith(color: OrangeColors.text),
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
        color: selected ? OrangeColors.raised : OrangeColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? OrangeColors.accent : OrangeColors.outline,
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
                      color: OrangeColors.accent,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    type.formLabel,
                    style: OrangeTypography.bodyMuted.copyWith(
                      color: selected ? OrangeColors.accent : OrangeColors.text,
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

class _PendingPhotoCard extends StatelessWidget {
  final Uint8List bytes;
  final TextEditingController detailsController;
  final FocusNode detailsFocus;
  final bool controlsDisabled;
  final bool removeDisabled;
  final VoidCallback onEstimate;
  final VoidCallback onRemove;

  const _PendingPhotoCard({
    required this.bytes,
    required this.detailsController,
    required this.detailsFocus,
    required this.controlsDisabled,
    required this.removeDisabled,
    required this.onEstimate,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return KineticCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: Image.memory(
                bytes,
                width: double.infinity,
                fit: BoxFit.cover,
                semanticLabel: 'Selected meal photo preview',
                errorBuilder: (context, error, stackTrace) => Container(
                  height: 120,
                  width: double.infinity,
                  alignment: Alignment.center,
                  color: OrangeColors.raised,
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    "Couldn't display this photo preview.",
                    style: OrangeTypography.bodyMuted,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          KineticInput(
            label: 'Add details',
            hintText: 'e.g., cooked in ghee, ate half',
            controller: detailsController,
            focusNode: detailsFocus,
            enabled: !controlsDisabled,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            minLines: 2,
            maxLines: 4,
            inputFormatters: const [
              CodePointLimitingTextInputFormatter(
                MealLimits.estimateTextMaxLength,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Outlined: "Save meal" is the screen's one filled button.
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  foregroundColor: OrangeColors.text,
                  foregroundBuilder: roomForWrappedLabel,
                  side: const BorderSide(color: OrangeColors.outline),
                ),
                onPressed: controlsDisabled ? null : onEstimate,
                icon: const Icon(Icons.auto_awesome_outlined),
                label: const Text('Estimate'),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  foregroundColor: OrangeColors.textSecondary,
                  foregroundBuilder: roomForWrappedLabel,
                ),
                onPressed: removeDisabled ? null : onRemove,
                child: const Text('Remove photo'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EstimateSummaryCard extends ConsumerWidget {
  final MealEstimate estimate;

  const _EstimateSummaryCard({required this.estimate});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final IconData confidenceIcon = switch (estimate.confidence) {
      EstimateConfidence.high => Icons.check_circle_outline,
      EstimateConfidence.medium => Icons.help_outline,
      EstimateConfidence.low => Icons.info_outline,
    };
    final suggestionsHtml = estimate.searchSuggestionsHtml;
    final suggestionsBuilder = ref.watch(searchSuggestionsBuilderProvider);
    final hideSourcesForUnsupportedPlatform =
        suggestionsHtml != null && suggestionsBuilder == null;

    return KineticCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                'Estimate',
                style: OrangeTypography.cardTitle.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    confidenceIcon,
                    size: 16,
                    color: OrangeColors.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      estimate.confidence.label,
                      style: OrangeTypography.cardSubtitle.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final dish in estimate.dishes) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(dish.name, style: OrangeTypography.bodyMuted),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${formatCommaInt(dish.calories)} kcal',
                    style: OrangeTypography.bodyMuted.copyWith(
                      color: OrangeColors.text,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
          const Divider(height: 16, color: OrangeColors.divider),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Total',
                  style: OrangeTypography.bodyMuted.copyWith(
                    color: OrangeColors.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${formatCommaInt(estimate.total.calories)} kcal',
                style: OrangeTypography.bodyMuted.copyWith(
                  color: OrangeColors.text,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Check the numbers and change anything that looks wrong.',
            style: OrangeTypography.cardSubtitle,
          ),
          const Divider(height: 16, color: OrangeColors.divider),
          if (hideSourcesForUnsupportedPlatform)
            Text(
              'Web sources are shown in the Android and iOS apps.',
              style: OrangeTypography.cardSubtitle,
            )
          else ...[
            if (estimate.sources.isEmpty)
              Text(
                'No web source was found for this estimate.',
                style: OrangeTypography.cardSubtitle,
              )
            else ...[
              Text(
                'Top source',
                style: OrangeTypography.cardSubtitle.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              _SourceLinkTile(
                source: estimate.sources.first,
                onTap: () => unawaited(
                  openHttpsSourceLink(context, ref, estimate.sources.first.url),
                ),
              ),
              if (estimate.sources.length > 1) ...[
                const SizedBox(height: 8),
                Text(
                  'Other sources',
                  style: OrangeTypography.cardSubtitle.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                for (final source in estimate.sources.skip(1))
                  _SourceLinkTile(
                    source: source,
                    onTap: () => unawaited(
                      openHttpsSourceLink(context, ref, source.url),
                    ),
                  ),
              ],
            ],
            if (suggestionsHtml != null && suggestionsBuilder != null) ...[
              const SizedBox(height: 10),
              KeyedSubtree(
                key: ValueKey(suggestionsHtml),
                child: suggestionsBuilder(suggestionsHtml),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _SourceLinkTile extends StatelessWidget {
  final EstimateSource source;
  final VoidCallback onTap;

  const _SourceLinkTile({required this.source, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      link: true,
      label: '${source.title}, opens in browser',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      source.title,
                      style: OrangeTypography.bodyMuted.copyWith(
                        color: OrangeColors.accent,
                        decoration: TextDecoration.underline,
                        decorationColor: OrangeColors.accent,
                      ),
                      softWrap: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.open_in_new,
                    size: 16,
                    color: OrangeColors.accent,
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
