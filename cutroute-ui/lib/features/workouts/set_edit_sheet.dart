import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/api/api_exception.dart';
import '../../core/theme/orange_theme.dart';
import '../../core/utils/pluralize.dart';
import '../../core/widgets/confirm_destructive.dart';
import '../../core/widgets/error_banner.dart';
import '../../core/widgets/number_stepper.dart';
import '../lifts/lift_logic.dart';
import 'active_workout_logic.dart';
import 'dropset_logic.dart';

/// Opens [SetEditSheet] using [showOrangeModalBottomSheet].
Future<void> showSetEditSheet({
  required BuildContext context,
  required int setNumber,
  required String exerciseName,
  required double initialWeightKg,
  required int initialReps,
  required Future<bool> Function(double weightKg, int reps) onSave,
  Future<bool> Function()? onDelete,
  int? dropNumber,
  int dropCount = 0,
}) {
  return showOrangeModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    enableDrag: false,
    builder: (sheetContext) => SetEditSheet(
      setNumber: setNumber,
      exerciseName: exerciseName,
      initialWeightKg: initialWeightKg,
      initialReps: initialReps,
      onSave: onSave,
      onDelete: onDelete,
      dropNumber: dropNumber,
      dropCount: dropCount,
    ),
  );
}

/// Asks which part of a dropset to change. [parts] is the main set followed by
/// its drops; returns the chosen index, or null when closed.
Future<int?> showSetPartSheet({
  required BuildContext context,
  required int setNumber,
  required String exerciseName,
  required List<SetEntry> parts,
}) {
  return showOrangeModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => _SetPartSheet(
      setNumber: setNumber,
      exerciseName: exerciseName,
      parts: parts,
    ),
  );
}

class _SetPartSheet extends StatelessWidget {
  final int setNumber;
  final String exerciseName;
  final List<SetEntry> parts;

  const _SetPartSheet({
    required this.setNumber,
    required this.exerciseName,
    required this.parts,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            'Set $setNumber',
                            style: OrangeTypography.screenTitle,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(exerciseName, style: OrangeTypography.bodyMuted),
                        const SizedBox(height: 4),
                        Text(
                          'Choose which part to change',
                          style: OrangeTypography.bodyMuted,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.close, color: OrangeColors.text),
                    tooltip: 'Close',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < parts.length; i++) _partRow(context, i),
            ],
          ),
        ),
      ),
    );
  }

  Widget _partRow(BuildContext context, int index) {
    final part = parts[index];
    final name = index == 0 ? 'Main set' : 'Drop ${part.dropIndex}';
    void choose() => Navigator.of(context).pop(index);

    return Semantics(
      button: true,
      excludeSemantics: true,
      label: '$name, ${formatSetSpoken(part.weightKg, part.reps)}',
      onTap: choose,
      child: InkWell(
        key: Key('set-part-$index'),
        borderRadius: BorderRadius.circular(10),
        onTap: choose,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: OrangeColors.divider)),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(name, style: OrangeTypography.body),
              Text(
                formatSetDisplay(part.weightKg, part.reps),
                style: OrangeTypography.body.copyWith(
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _EditAction { save, delete }

/// Bottom sheet for changing a logged set's weight and reps, and optionally
/// deleting it. Reused by both active and finished workouts.
class SetEditSheet extends StatefulWidget {
  final int setNumber;
  final String exerciseName;
  final double initialWeightKg;
  final int initialReps;
  final Future<bool> Function(double weightKg, int reps) onSave;
  final Future<bool> Function()? onDelete;

  /// The drop number when the row is a drop, null when it is a main set.
  final int? dropNumber;

  /// How many drops a main set has; they are deleted with it.
  final int dropCount;

  const SetEditSheet({
    super.key,
    required this.setNumber,
    required this.exerciseName,
    required this.initialWeightKg,
    required this.initialReps,
    required this.onSave,
    this.onDelete,
    this.dropNumber,
    this.dropCount = 0,
  });

  @override
  State<SetEditSheet> createState() => _SetEditSheetState();
}

class _SetEditSheetState extends State<SetEditSheet> {
  late double _weightKg = widget.initialWeightKg;
  late int _reps = widget.initialReps;
  _EditAction? _running;
  _EditAction? _failed;
  String? _errorMessage;
  bool _confirming = false;

  bool get _isDrop => widget.dropNumber != null;
  String get _noun => _isDrop ? 'drop' : 'set';

  void _closeThisSheetOnly(ModalRoute<dynamic>? sheetRoute) {
    if (!mounted) return;
    final navigator = Navigator.of(context);
    if (sheetRoute == null) {
      navigator.pop();
      return;
    }
    if (!sheetRoute.isActive) return;
    if (sheetRoute.isCurrent) {
      navigator.pop();
    } else {
      navigator.removeRoute(sheetRoute);
    }
  }

  Future<void> _save() async {
    if (_running != null || _confirming) return;
    final sheetRoute = ModalRoute.of(context);
    setState(() {
      _running = _EditAction.save;
      _errorMessage = null;
    });
    try {
      final didSave = await widget.onSave(_weightKg, _reps);
      if (!mounted) return;
      if (didSave) {
        _closeThisSheetOnly(sheetRoute);
      } else {
        setState(() {
          _running = null;
          _failed = _EditAction.save;
          _errorMessage =
              "Couldn't save this $_noun right now. Please try again.";
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _running = null;
        _failed = _EditAction.save;
        _errorMessage = userMessageFor(e);
      });
    }
  }

  Future<void> _confirmAndDelete() async {
    final onDelete = widget.onDelete;
    if (_running != null || _confirming || onDelete == null) return;
    _confirming = true;
    final bool confirmed;
    try {
      final setValues = widget.initialWeightKg == 0
          ? pluralize(widget.initialReps, 'rep')
          : '${formatWeight(widget.initialWeightKg)} kg × ${widget.initialReps}';
      final drops = widget.dropCount;
      final withDrops = drops == 1 ? 'its drop' : 'its $drops drops';
      final hasDrops = !_isDrop && drops > 0;
      final title = _isDrop
          ? 'Delete drop ${widget.dropNumber} of set ${widget.setNumber}?'
          : hasDrops
          ? 'Delete set ${widget.setNumber} and $withDrops?'
          : 'Delete set ${widget.setNumber}?';
      final removed = hasDrops ? '$setValues and $withDrops' : setValues;
      confirmed = await confirmDestructive(
        context,
        title: title,
        message:
            "This removes $removed from ${widget.exerciseName}. This can't be undone.",
        confirmLabel: 'Delete $_noun',
      );
    } finally {
      _confirming = false;
    }
    if (!confirmed || !mounted) return;
    await _delete();
  }

  Future<void> _delete() async {
    final onDelete = widget.onDelete;
    if (_running != null || onDelete == null) return;
    final sheetRoute = ModalRoute.of(context);
    setState(() {
      _running = _EditAction.delete;
      _errorMessage = null;
    });
    try {
      final didDelete = await onDelete();
      if (!mounted) return;
      if (didDelete) {
        _closeThisSheetOnly(sheetRoute);
      } else {
        setState(() {
          _running = null;
          _failed = _EditAction.delete;
          _errorMessage =
              "Couldn't delete this $_noun right now. Please try again.";
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _running = null;
        _failed = _EditAction.delete;
        _errorMessage = userMessageFor(e);
      });
    }
  }

  void _retry() {
    if (_failed == _EditAction.delete) {
      _delete();
    } else {
      _save();
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _running != null;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final labelStyle = OrangeTypography.cardSubtitle.copyWith(
      color: OrangeColors.textSecondary,
      fontWeight: FontWeight.w600,
    );

    return PopScope(
      canPop: !busy,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                _isDrop
                                    ? 'Edit set ${widget.setNumber}, drop ${widget.dropNumber}'
                                    : 'Edit set ${widget.setNumber}',
                                style: OrangeTypography.screenTitle,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.exerciseName,
                              style: OrangeTypography.bodyMuted,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.close, color: OrangeColors.text),
                        tooltip: 'Close',
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onPressed: busy
                            ? null
                            : () => _closeThisSheetOnly(ModalRoute.of(context)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  AbsorbPointer(
                    absorbing: busy,
                    child: ExcludeSemantics(
                      excluding: busy,
                      child: Opacity(
                        opacity: busy ? 0.5 : 1.0,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            ExcludeSemantics(
                              child: Text('Weight', style: labelStyle),
                            ),
                            const SizedBox(height: 6),
                            NumberStepper(
                              label: 'Weight',
                              value: _weightKg,
                              unit: 'kg',
                              spokenUnit: 'kilograms',
                              step: 2.5,
                              min: 0,
                              max: 1000,
                              orangeCard: true,
                              minusKey: const Key('edit-set-weight-minus'),
                              plusKey: const Key('edit-set-weight-plus'),
                              onChanged: (val) {
                                setState(() => _weightKg = val.toDouble());
                              },
                            ),
                            const SizedBox(height: 16),
                            ExcludeSemantics(
                              child: Text('Reps', style: labelStyle),
                            ),
                            const SizedBox(height: 6),
                            NumberStepper(
                              label: 'Reps',
                              value: _reps,
                              step: 1,
                              min: 0,
                              max: 100,
                              orangeCard: true,
                              minusKey: const Key('edit-set-reps-minus'),
                              plusKey: const Key('edit-set-reps-plus'),
                              onChanged: (val) {
                                setState(() => _reps = val.toInt());
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 16),
                    ErrorBanner(_errorMessage!, onRetry: busy ? null : _retry),
                  ],
                  const SizedBox(height: 24),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: OrangeColors.accent,
                      foregroundColor: OrangeColors.onAccent,
                      minimumSize: const Size.fromHeight(48),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: busy ? null : _save,
                    child: _running == _EditAction.save
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: OrangeColors.onAccent,
                            ),
                          )
                        : Text(
                            'Save',
                            style: GoogleFonts.inter(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: OrangeColors.onAccent,
                            ),
                          ),
                  ),
                  if (widget.onDelete != null) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: OrangeColors.error,
                      ),
                      onPressed: busy ? null : _confirmAndDelete,
                      child: _running == _EditAction.delete
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: OrangeColors.error,
                              ),
                            )
                          : Text('Delete $_noun'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
