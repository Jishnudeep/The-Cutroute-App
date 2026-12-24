import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/utils/date_formatting.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/number_stepper.dart';
import '../features/profile/profile_models.dart';
import '../features/profile/profile_repository.dart';
import '../features/profile/profile_validation.dart';
import '../features/weight/weight_logic.dart';
import '../features/weight/weight_models.dart';
import '../features/weight/weight_providers.dart';
import '../features/weight/weight_repository.dart';

Future<void> showLogWeightSheet(BuildContext context, {DateTime? date}) {
  return showOrangeModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => LogWeightSheet(date: date),
  );
}

class LogWeightSheet extends ConsumerStatefulWidget {
  final DateTime? date;

  const LogWeightSheet({super.key, this.date});

  @override
  ConsumerState<LogWeightSheet> createState() => _LogWeightSheetState();
}

class _LogWeightSheetState extends ConsumerState<LogWeightSheet> {
  double? _stepperValue;
  final TextEditingController _textController = TextEditingController();
  bool _initialized = false;
  String? _inputError;
  String? _saveError;
  bool _saving = false;
  late DateTime _openedDay;
  late DateTime _targetDay;

  @override
  void initState() {
    super.initState();
    _openedDay = stripTime(ref.read(weightClockProvider)());
    _targetDay = widget.date != null ? stripTime(widget.date!) : _openedDay;
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _initIfReady(
    List<WeightLogEntry> history,
    WeightTrend? trend,
    WeightLogEntry? latest,
    Profile? profile,
  ) {
    if (_initialized) return;
    final prefill = resolveWeightSheetPrefill(
      targetDay: _targetDay,
      history: history,
      trend: trend,
      latest: latest,
      profile: profile,
    );
    if (prefill != null) {
      _stepperValue = roundWeightKg(
        prefill,
      ).clamp(ProfileLimits.weightKgMin, ProfileLimits.weightKgMax);
    }
    _initialized = true;
  }

  WeightLogEntry? _existingForTargetDay(
    List<WeightLogEntry> history,
    WeightLogEntry? latest,
  ) {
    for (final e in history) {
      if (stripTime(e.date) == _targetDay) return e;
    }
    if (latest != null && stripTime(latest.date) == _targetDay) {
      return latest;
    }
    return null;
  }

  double? _fallbackDayWeight(WeightTrend? trend) {
    if (trend == null) return null;
    for (final p in trend.points) {
      if (stripTime(p.date) == _targetDay) return p.weightKg;
    }
    if (_targetDay == _openedDay &&
        trend.latestDate != null &&
        stripTime(trend.latestDate!) == _openedDay) {
      return trend.latestWeightKg;
    }
    return null;
  }

  bool get _hasValidWeight {
    if (_stepperValue != null) {
      return _stepperValue! >= ProfileLimits.weightKgMin &&
          _stepperValue! <= ProfileLimits.weightKgMax;
    }
    final text = _textController.text.trim();
    if (text.isEmpty) return false;
    return validateWeightKg(text) == null;
  }

  double? get _resolvedWeight {
    if (_stepperValue != null) return roundWeightKg(_stepperValue!);
    final parsed = parseDecimal(_textController.text);
    if (parsed == null) return null;
    if (parsed < ProfileLimits.weightKgMin ||
        parsed > ProfileLimits.weightKgMax) {
      return null;
    }
    return roundWeightKg(parsed);
  }

  Future<void> _save() async {
    if (_saving) return;
    final weight = _resolvedWeight;
    if (weight == null) return;

    // Capture dependencies before any await so closing the sheet mid-save is
    // safe and still refreshes the trend and profile.
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context);
    final weightRepo = container.read(weightRepositoryProvider);
    final profileRepo = container.read(profileRepositoryProvider);

    // When opened for today, use the live clock at save time (handles midnight
    // rollover while the sheet is open). When opened for a past day, save to
    // that explicit day.
    final todayAtSave = stripTime(container.read(weightClockProvider)());
    final saveDay = widget.date != null ? _targetDay : todayAtSave;
    final saveDate = formatWireDate(saveDay);

    setState(() {
      _saving = true;
      _saveError = null;
    });

    try {
      await weightRepo.logWeight(weightKg: weight, date: saveDate);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = userMessageFor(err);
      });
      return;
    }

    WeightLogEntry? latestAfter;
    var latestFetchFailed = false;
    try {
      latestAfter = await weightRepo.getLatest();
    } catch (_) {
      latestFetchFailed = true;
    }

    final shouldUpdateProfile = shouldUpdateProfileWeight(
      savedDay: saveDay,
      today: todayAtSave,
      latest: latestAfter,
      latestFetchFailed: latestFetchFailed,
    );

    var profileUpdated = true;
    if (shouldUpdateProfile) {
      try {
        await profileRepo.update({'weight_kg': weight});
      } catch (_) {
        profileUpdated = false;
      }
    }

    container.invalidate(weightTrendProvider);
    container.invalidate(latestWeightLogProvider);
    container.invalidate(weightHistoryProvider);
    if (shouldUpdateProfile) {
      container.invalidate(profileProvider);
    }

    if (mounted) {
      navigator.pop();
    }
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          profileUpdated
              ? 'Weight saved'
              : 'Weigh-in saved. Your profile still shows the old weight.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trendAsync = ref.watch(weightTrendProvider);
    final latestAsync = ref.watch(latestWeightLogProvider);
    final historyAsync = ref.watch(weightHistoryProvider);
    final profileAsync = ref.watch(profileProvider);

    final stillLoading =
        !_initialized &&
        (trendAsync.isLoading ||
            latestAsync.isLoading ||
            historyAsync.isLoading ||
            profileAsync.isLoading);

    final trend = trendAsync.asData?.value;
    final latest = latestAsync.asData?.value;
    final history = historyAsync.asData?.value ?? const <WeightLogEntry>[];
    final profile = profileAsync.asData?.value;

    if (!stillLoading) {
      _initIfReady(history, trend, latest, profile);
    }

    final existingForDay = _existingForTargetDay(history, latest);
    final replaceMessage = formatReplaceDayMessage(
      targetDay: _targetDay,
      today: _openedDay,
      existingForDay: existingForDay,
      fallbackDayWeightKg: _fallbackDayWeight(trend),
    );

    final viewInsets = MediaQuery.viewInsetsOf(context);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: viewInsets.bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: OrangeColors.outline.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Semantics(
                header: true,
                child: Text('Log weight', style: OrangeTypography.screenTitle),
              ),
              const SizedBox(height: 4),
              Text(
                formatSheetDaySubtitle(_targetDay, _openedDay),
                style: OrangeTypography.bodyMuted,
              ),
              if (replaceMessage != null) ...[
                const SizedBox(height: 6),
                Text(
                  replaceMessage,
                  style: OrangeTypography.cardSubtitle.copyWith(
                    color: OrangeColors.text,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              if (stillLoading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: CircularProgressIndicator(
                      color: OrangeColors.accent,
                    ),
                  ),
                )
              else if (_stepperValue != null)
                Center(
                  child: NumberStepper(
                    label: 'Weight',
                    value: _stepperValue!,
                    unit: 'kg',
                    spokenUnit: 'kilograms',
                    step: 0.1,
                    min: ProfileLimits.weightKgMin,
                    max: ProfileLimits.weightKgMax,
                    orangeCard: true,
                    onChanged: (next) {
                      setState(() {
                        _stepperValue = roundWeightKg(next.toDouble());
                        _saveError = null;
                      });
                    },
                  ),
                )
              else
                TextField(
                  controller: _textController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: OrangeTypography.body,
                  onChanged: (value) {
                    setState(() {
                      _inputError = validateWeightKg(value);
                      _saveError = null;
                    });
                  },
                  decoration: InputDecoration(
                    labelText: 'Weight in kg',
                    labelStyle: OrangeTypography.bodyMuted,
                    suffixText: 'kg',
                    suffixStyle: OrangeTypography.bodyMuted,
                    filled: true,
                    fillColor: OrangeColors.raised,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: OrangeColors.outline),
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
                      borderSide: const BorderSide(color: OrangeColors.error),
                    ),
                    focusedErrorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: OrangeColors.error,
                        width: 2,
                      ),
                    ),
                    error: _inputError == null
                        ? null
                        : Semantics(
                            liveRegion: true,
                            child: Text(
                              _inputError!,
                              style: OrangeTypography.cardSubtitle.copyWith(
                                color: OrangeColors.error,
                              ),
                            ),
                          ),
                  ),
                ),
              if (_saveError != null) ...[
                const SizedBox(height: 16),
                ErrorBanner(_saveError!),
              ],
              const SizedBox(height: 20),
              ElevatedButton(
                key: const Key('log-weight-save-button'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: OrangeColors.accent,
                  foregroundColor: OrangeColors.onAccent,
                  disabledBackgroundColor: OrangeColors.accent.withValues(
                    alpha: 0.35,
                  ),
                  disabledForegroundColor: OrangeColors.onAccent.withValues(
                    alpha: 0.6,
                  ),
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: (!_hasValidWeight || _saving || stillLoading)
                    ? null
                    : _save,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: OrangeColors.onAccent,
                        ),
                      )
                    : const Text('Save'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
