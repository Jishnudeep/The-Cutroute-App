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
  });

  String get _displayValue {
    if (value is double || step is double) {
      return value.toStringAsFixed(1);
    }
    return value.toString();
  }

  void _showEditDialog(BuildContext context) {
    final controller = TextEditingController(text: _displayValue);
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: AppColors.surfaceContainer,
          title: Text('Edit $label', style: AppTypography.titleMedium),
          content: TextField(
            controller: controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            autofocus: true,
            style: AppTypography.headlineMedium,
            decoration: InputDecoration(
              suffixText: unit.isNotEmpty ? unit : null,
              suffixStyle: AppTypography.titleMedium.copyWith(
                color: AppColors.onSurfaceVariant,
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
    final effectiveSemantics =
        semanticsLabel ??
        '$label, $_displayValue ${unit.isNotEmpty ? unit : ''}, adjustable';

    return Semantics(
      label: effectiveSemantics,
      container: true,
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
            constraints: const BoxConstraints(maxWidth: 280),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _displayValue,
                              style: AppTypography.metric.copyWith(
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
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
