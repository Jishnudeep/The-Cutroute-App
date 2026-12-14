/// Reads a number typed by a person. Accepts a comma as the decimal mark.
/// Returns null for empty or unreadable text, and for NaN or infinity.
double? parseDecimal(String? text) {
  final cleaned = (text ?? '').trim().replaceAll(',', '.');
  if (cleaned.isEmpty) return null;
  final value = double.tryParse(cleaned);
  if (value == null || value.isNaN || value.isInfinite) return null;
  return value;
}

/// Reads a whole number typed by a person. Null when empty or not whole.
int? parseWholeNumber(String? text) {
  final cleaned = (text ?? '').trim();
  if (cleaned.isEmpty) return null;
  return int.tryParse(cleaned);
}
