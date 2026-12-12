import 'profile_models.dart';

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

bool _isBlank(String? text) => (text ?? '').trim().isEmpty;

String _bound(num value) =>
    value == value.truncate() ? value.toInt().toString() : value.toString();

/// Empty is fine (every onboarding field is optional); anything typed must
/// be inside the range the server accepts.
String? validateAge(String? text) {
  if (_isBlank(text)) return null;
  final age = parseWholeNumber(text);
  if (age == null || age < ProfileLimits.ageMin || age > ProfileLimits.ageMax) {
    return 'Enter an age between ${ProfileLimits.ageMin} and '
        '${ProfileLimits.ageMax}';
  }
  return null;
}

String? validateHeightCm(String? text) {
  if (_isBlank(text)) return null;
  final value = parseDecimal(text);
  if (value == null ||
      value < ProfileLimits.heightCmMin ||
      value > ProfileLimits.heightCmMax) {
    return 'Enter a height between ${_bound(ProfileLimits.heightCmMin)} and '
        '${_bound(ProfileLimits.heightCmMax)} cm';
  }
  return null;
}

String? validateWeightKg(String? text, {String noun = 'weight'}) {
  if (_isBlank(text)) return null;
  final value = parseDecimal(text);
  if (value == null ||
      value < ProfileLimits.weightKgMin ||
      value > ProfileLimits.weightKgMax) {
    return 'Enter a $noun between ${_bound(ProfileLimits.weightKgMin)} and '
        '${_bound(ProfileLimits.weightKgMax)} kg';
  }
  return null;
}
