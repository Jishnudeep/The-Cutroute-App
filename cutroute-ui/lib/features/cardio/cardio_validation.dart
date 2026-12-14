import '../../core/utils/number_parsing.dart';
import 'cardio_models.dart';

String? validateCardioMinutes(String? text) {
  final value = parseWholeNumber(text);
  if (value == null ||
      value < CardioLimits.durationMinutesMin ||
      value > CardioLimits.durationMinutesMax) {
    return 'Enter minutes from 1 to 600.';
  }
  return null;
}

String? validateCardioDistanceKm(String? text) {
  final trimmed = (text ?? '').trim();
  if (trimmed.isEmpty) return null;
  final normalized = trimmed.replaceAll(',', '.');
  if (!RegExp(r'^[+-]?(\d+(\.\d*)?|\.\d+)$').hasMatch(normalized)) {
    return 'Enter distance from 0 to 500 km.';
  }
  final value = parseDecimal(trimmed);
  if (value == null ||
      value < CardioLimits.distanceKmMin ||
      value > CardioLimits.distanceKmMax) {
    return 'Enter distance from 0 to 500 km.';
  }
  final dotIndex = normalized.indexOf('.');
  if (dotIndex != -1) {
    final decimals = normalized.length - dotIndex - 1;
    if (decimals > 2) {
      return 'Enter at most 2 decimal places.';
    }
  }
  return null;
}

String? validateCardioCalories(String? text) {
  final trimmed = (text ?? '').trim();
  if (trimmed.isEmpty) return null;
  final value = parseWholeNumber(trimmed);
  if (value == null ||
      value < CardioLimits.caloriesMin ||
      value > CardioLimits.caloriesMax) {
    return 'Enter calories from 0 to 5,000.';
  }
  return null;
}

String? validateSteps(String? text) {
  final value = parseWholeNumber(text);
  if (value == null ||
      value < CardioLimits.stepsMin ||
      value > CardioLimits.stepsMax) {
    return 'Enter steps from 0 to 100,000.';
  }
  return null;
}
