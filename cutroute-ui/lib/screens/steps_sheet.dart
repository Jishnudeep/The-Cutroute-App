import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api/api_exception.dart';
import '../core/theme/colors.dart';
import '../core/theme/orange_theme.dart';
import '../core/theme/typography.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_input.dart';
import '../features/cardio/cardio_logic.dart';
import '../features/cardio/cardio_models.dart';
import '../features/cardio/cardio_providers.dart';
import '../features/cardio/cardio_repository.dart';
import '../features/cardio/cardio_validation.dart';
import '../features/today/today_providers.dart';
import '../features/workouts/workout_progress_providers.dart';

/// Opens the shared steps entry bottom sheet for [day].
///
/// Pass [onSave] when the caller owns an optimistic controller (Cardio tab).
/// When omitted (Today), saves directly via [CardioRepository] and invalidates
/// Today, Progress, and Cardio steps providers without triggering an unrelated
/// cardio sessions load.
///
/// When [followClock] is true (opened for today), saving uses the live clock
/// at save time so a sheet left open past midnight saves to the new day.
/// When [fetchInitialIfMissing] is true and [initialSteps] is null, fetches the
/// existing step count for [day] before allowing Save so an existing past-day
/// value is never silently replaced with a blank.
Future<bool> showStepsSheet(
  BuildContext context, {
  required DateTime day,
  required DateTime today,
  int? initialSteps,
  bool orangeTheme = false,
  bool followClock = false,
  bool fetchInitialIfMissing = false,
  Future<void> Function(int stepCount)? onSave,
}) async {
  bool? saved;
  if (orangeTheme) {
    saved = await showOrangeModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => StepsSheet(
        day: day,
        today: today,
        initialSteps: initialSteps,
        orangeTheme: true,
        followClock: followClock,
        fetchInitialIfMissing: fetchInitialIfMissing,
        onSave: onSave,
      ),
    );
  } else {
    saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      backgroundColor: AppColors.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => StepsSheet(
        day: day,
        today: today,
        initialSteps: initialSteps,
        orangeTheme: false,
        followClock: followClock,
        fetchInitialIfMissing: fetchInitialIfMissing,
        onSave: onSave,
      ),
    );
  }
  return saved == true;
}

class StepsSheet extends ConsumerStatefulWidget {
  final DateTime day;
  final DateTime today;
  final int? initialSteps;
  final bool orangeTheme;
  final bool followClock;
  final bool fetchInitialIfMissing;
  final Future<void> Function(int stepCount)? onSave;

  const StepsSheet({
    super.key,
    required this.day,
    required this.today,
    this.initialSteps,
    this.orangeTheme = false,
    this.followClock = false,
    this.fetchInitialIfMissing = false,
    this.onSave,
  });

  @override
  ConsumerState<StepsSheet> createState() => _StepsSheetState();
}

class _StepsSheetState extends ConsumerState<StepsSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialSteps?.toString() ?? '',
  );
  final _focusNode = FocusNode();
  bool _submitted = false;
  bool _touched = false;
  bool _isSaving = false;
  bool _loadingInitial = false;
  String? _loadError;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    if (widget.fetchInitialIfMissing && widget.initialSteps == null) {
      _loadInitialForDay();
    }
  }

  Future<void> _loadInitialForDay() async {
    setState(() {
      _loadingInitial = true;
      _loadError = null;
    });
    try {
      final list = await ref.read(cardioRepositoryProvider).listSteps(days: 31);
      if (!mounted) return;
      final existing = stepsForDay(list, stripTime(widget.day));
      setState(() {
        if (existing != null && _controller.text.isEmpty) {
          _controller.text = existing.toString();
        }
        _loadingInitial = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingInitial = false;
        _loadError = userMessageFor(e);
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (_isSaving || _loadingInitial || _loadError != null) return;
    setState(() {
      _submitted = true;
      _saveError = null;
    });
    final error = validateSteps(_controller.text);
    if (error != null) {
      _focusNode.requestFocus();
      return;
    }
    final count = parseStepsInput(_controller.text);
    if (count == null ||
        count < CardioLimits.stepsMin ||
        count > CardioLimits.stepsMax) {
      _focusNode.requestFocus();
      return;
    }
    // Capture dependencies before any await so closing mid-save is safe.
    final container = ProviderScope.containerOf(context, listen: false);
    final customSave = widget.onSave;
    final saveDay = widget.followClock
        ? stripTime(container.read(todayClockProvider)())
        : stripTime(widget.day);
    final wireDate = formatWireDate(saveDay);

    setState(() => _isSaving = true);
    try {
      if (customSave != null) {
        await customSave(count);
      } else {
        await container
            .read(cardioRepositoryProvider)
            .saveSteps(stepCount: count, date: wireDate);
        container.invalidate(cardioControllerProvider);
      }
      container.invalidate(todayStepsProvider);
      container.invalidate(progressStepsHistoryProvider);

      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route != null && route.isCurrent) {
        Navigator.of(context).pop(true);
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
  }

  @override
  Widget build(BuildContext context) {
    final stepsTitle = formatStepsForDayLabel(widget.day, widget.today);
    final fieldError = (_touched || _submitted)
        ? validateSteps(_controller.text)
        : null;
    final viewInsets = MediaQuery.viewInsetsOf(context);

    final isOrange = widget.orangeTheme;

    return PopScope(
      canPop: !_isSaving,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: viewInsets.bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.85,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (isOrange)
                          Center(
                            child: Container(
                              width: 36,
                              height: 4,
                              margin: const EdgeInsets.only(bottom: 16),
                              decoration: BoxDecoration(
                                color: OrangeColors.outline.withValues(
                                  alpha: 0.6,
                                ),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        Semantics(
                          header: true,
                          child: Text(
                            stepsTitle,
                            style: isOrange
                                ? OrangeTypography.screenTitle
                                : AppTypography.titleLarge.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "Type the number from your phone or watch. CutRoute doesn't read it for you.",
                          style: isOrange
                              ? OrangeTypography.bodyMuted
                              : AppTypography.bodyMedium,
                        ),
                        const SizedBox(height: 16),
                        if (_loadingInitial)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                              child: CircularProgressIndicator(
                                color: OrangeColors.accent,
                              ),
                            ),
                          )
                        else if (_loadError != null)
                          ErrorBanner(_loadError!, onRetry: _loadInitialForDay)
                        else if (isOrange)
                          TextField(
                            controller: _controller,
                            focusNode: _focusNode,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            style: OrangeTypography.body,
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) => _handleSave(),
                            decoration: InputDecoration(
                              labelText: 'Steps',
                              labelStyle: OrangeTypography.bodyMuted,
                              hintText: '0 to 100,000',
                              hintStyle: OrangeTypography.bodyMuted,
                              filled: true,
                              fillColor: OrangeColors.raised,
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: OrangeColors.outline,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: OrangeColors.accent,
                                  width: 2,
                                ),
                              ),
                              errorBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: OrangeColors.error,
                                ),
                              ),
                              focusedErrorBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: OrangeColors.error,
                                  width: 2,
                                ),
                              ),
                              error: fieldError == null
                                  ? null
                                  : Semantics(
                                      liveRegion: true,
                                      child: Text(
                                        fieldError,
                                        style: OrangeTypography.cardSubtitle
                                            .copyWith(
                                              color: OrangeColors.error,
                                            ),
                                      ),
                                    ),
                            ),
                          )
                        else
                          KineticInput(
                            label: 'Steps',
                            hintText: '0 to 100,000',
                            controller: _controller,
                            focusNode: _focusNode,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            errorText: fieldError,
                            onFocusChange: (focused) {
                              if (!focused) {
                                setState(() => _touched = true);
                              }
                            },
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) => _handleSave(),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_saveError != null) ...[
                        ErrorBanner(_saveError!, onRetry: _handleSave),
                        const SizedBox(height: 12),
                      ],
                      if (isOrange)
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: OrangeColors.accent,
                            foregroundColor: OrangeColors.onAccent,
                            minimumSize: const Size(double.infinity, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed:
                              (_isSaving ||
                                  _loadingInitial ||
                                  _loadError != null)
                              ? null
                              : _handleSave,
                          child: _isSaving
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: OrangeColors.onAccent,
                                  ),
                                )
                              : const Text('Save'),
                        )
                      else
                        KineticButton(
                          text: 'Save',
                          variant: KineticButtonVariant.cardio,
                          isLoading: _isSaving,
                          onPressed: (_loadingInitial || _loadError != null)
                              ? null
                              : _handleSave,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
