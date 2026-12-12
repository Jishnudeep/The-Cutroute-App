import 'package:flutter/material.dart';
import '../theme/colors.dart';
import '../theme/typography.dart';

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

  String _format(num v) {
    if (value is double || step is double) {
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
    final controller = TextEditingController(text: _displayValue);
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: AppColors.surfaceContainer,
          title: Text('Edit $label', style: AppTypography.titleMedium),
          content: Semantics(
            label: label,
            child: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              autofocus: true,
              style: AppTypography.headlineMedium,
              decoration: InputDecoration(
                labelText: label,
                suffixText: unit.isNotEmpty ? unit : null,
                suffixStyle: AppTypography.titleMedium.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final parsed = num.tryParse(controller.text.trim());
                if (parsed != null) {
                  onChanged(parsed.clamp(min, max));
                }
                Navigator.of(ctx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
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
