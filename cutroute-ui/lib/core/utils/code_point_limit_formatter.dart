import 'package:flutter/services.dart';
import '../../features/nutrition/nutrition_logic.dart';

/// Limits input length by Unicode code points (scalar values) rather than
/// UTF-16 code units or grapheme clusters, matching backend validation.
class CodePointLimitingTextInputFormatter extends TextInputFormatter {
  final int maxCodePoints;

  const CodePointLimitingTextInputFormatter(this.maxCodePoints)
    : assert(maxCodePoints >= 0);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.runes.length <= maxCodePoints) {
      return newValue;
    }
    if (oldValue.selection.isCollapsed &&
        oldValue.text.runes.length == maxCodePoints &&
        !newValue.composing.isValid) {
      return oldValue;
    }
    final truncated = truncateCodePoints(text, maxCodePoints);
    final selection = newValue.selection;
    final clampedBase = selection.baseOffset.clamp(0, truncated.length);
    final clampedExtent = selection.extentOffset.clamp(0, truncated.length);
    return TextEditingValue(
      text: truncated,
      selection: TextSelection(
        baseOffset: clampedBase,
        extentOffset: clampedExtent,
      ),
      composing: TextRange.empty,
    );
  }
}
