import 'package:flutter/material.dart';
import '../theme/colors.dart';
import '../theme/typography.dart';
import '../utils/number_parsing.dart';

class NumberStepper extends StatelessWidget {
  final String label;
  final num value;
  final String unit;
  final num step;
  final num min;
  final num max;
  final ValueChanged<num> onChanged;
  final Key? minusKey;
  final Key? plusKey;
  final String? semanticsLabel;

  /// How the unit is spoken by a screen reader, for example "kilograms" for
  /// "kg". Defaults to [unit].
  final String? spokenUnit;

  const NumberStepper({
    super.key,
    required this.label,
    required this.value,
    this.unit = '',
    this.step = 1,
    this.min = 0,
    this.max = 1000,
    required this.onChanged,
    this.minusKey,
    this.plusKey,
    this.semanticsLabel,
    this.spokenUnit,
  });

  bool get _isDecimal => value is double || step is double;

  String _format(num v) {
    if (_isDecimal) {
      return v.toStringAsFixed(1);
    }
    return v.toString();
  }

  String get _displayValue => _format(value);

  String _spoken(num v) {
    final unitWords = spokenUnit ?? unit;
    return unitWords.isEmpty ? _format(v) : '${_format(v)} $unitWords';
  }

  void _showEditDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => _EditNumberDialog(
        label: label,
        unit: unit,
        initialText: _displayValue,
        isDecimal: _isDecimal,
        min: min,
        max: max,
        onSave: onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canIncrease = value < max;
    final canDecrease = value > min;

    // One adjustable control for a screen reader: swipe up or down to change
    // the value, double tap to type one. The visible label, value and the + and
    // - buttons are excluded below so nothing is read twice; the buttons stay
    // for fingers (and keep their tooltips).
    return Semantics(
      container: true,
      label: semanticsLabel ?? label,
      value: _spoken(value),
      increasedValue: canIncrease
          ? _spoken((value + step).clamp(min, max))
          : null,
      decreasedValue: canDecrease
          ? _spoken((value - step).clamp(min, max))
          : null,
      onIncrease: canIncrease
          ? () => onChanged((value + step).clamp(min, max))
          : null,
      onDecrease: canDecrease
          ? () => onChanged((value - step).clamp(min, max))
          : null,
      onTap: () => _showEditDialog(context),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            label.toUpperCase(),
            style: AppTypography.overline.copyWith(
              color: AppColors.onSurfaceVariant,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            constraints: const BoxConstraints(maxWidth: 320),
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Minus button (min 48dp)
                SizedBox(
                  width: 48,
                  height: 48,
                  child: IconButton(
                    key: minusKey,
                    icon: const Icon(Icons.remove, size: 22),
                    color: AppColors.onSurface,
                    tooltip: 'Decrease $label',
                    onPressed: value > min
                        ? () => onChanged((value - step).clamp(min, max))
                        : null,
                  ),
                ),
                // Tappable value
                Expanded(
                  child: InkWell(
                    onTap: () => _showEditDialog(context),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _displayValue,
                            style: AppTypography.metric.copyWith(
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          if (unit.isNotEmpty)
                            Text(
                              unit,
                              style: AppTypography.labelSmall.copyWith(
                                color: AppColors.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                // Plus button (min 48dp)
                SizedBox(
                  width: 48,
                  height: 48,
                  child: IconButton(
                    key: plusKey,
                    icon: const Icon(Icons.add, size: 22),
                    color: AppColors.onSurface,
                    tooltip: 'Increase $label',
                    onPressed: value < max
                        ? () => onChanged((value + step).clamp(min, max))
                        : null,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EditNumberDialog extends StatefulWidget {
  final String label;
  final String unit;
  final String initialText;
  final bool isDecimal;
  final num min;
  final num max;
  final ValueChanged<num> onSave;

  const _EditNumberDialog({
    required this.label,
    required this.unit,
    required this.initialText,
    required this.isDecimal,
    required this.min,
    required this.max,
    required this.onSave,
  });

  @override
  State<_EditNumberDialog> createState() => _EditNumberDialogState();
}

class _EditNumberDialogState extends State<_EditNumberDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _formatLimit(num v) =>
      v == v.truncate() ? v.toInt().toString() : v.toString();

  void _submit() {
    final parsed = widget.isDecimal
        ? parseDecimal(_controller.text)
        : parseWholeNumber(_controller.text);
    if (parsed == null || parsed < widget.min || parsed > widget.max) {
      setState(() {
        _error =
            'Enter a number between ${_formatLimit(widget.min)} and '
            '${_formatLimit(widget.max)}.';
      });
      return;
    }
    widget.onSave(parsed);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surfaceContainer,
      scrollable: true,
      title: Text('Edit ${widget.label}', style: AppTypography.titleMedium),
      content: Semantics(
        label: widget.label,
        child: TextField(
          controller: _controller,
          keyboardType: widget.isDecimal
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.number,
          autofocus: true,
          style: AppTypography.headlineMedium,
          onChanged: (_) {
            if (_error != null) {
              setState(() => _error = null);
            }
          },
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: widget.label,
            suffixText: widget.unit.isNotEmpty ? widget.unit : null,
            suffixStyle: AppTypography.titleMedium.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
            error: _error == null
                ? null
                : Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: Theme.of(context).inputDecorationTheme.errorStyle,
                    ),
                  ),
          ),
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
