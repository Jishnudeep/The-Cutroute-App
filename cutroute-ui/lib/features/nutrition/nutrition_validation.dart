import '../../core/utils/number_parsing.dart';
import 'nutrition_models.dart';

String? validateMealName(String? text) {
  final trimmed = (text ?? '').trim();
  if (trimmed.isEmpty) {
    return 'Enter what you ate.';
  }
  if (trimmed.length > MealLimits.nameMaxLength) {
    return 'Use ${MealLimits.nameMaxLength} characters or fewer.';
  }
  return null;
}

String? validateMealCalories(String? text) {
  final value = parseWholeNumber(text);
  if (value == null ||
      value < MealLimits.caloriesMin ||
      value > MealLimits.caloriesMax) {
    return 'Enter calories from 0 to 5,000.';
  }
  return null;
}

String? validateMealMacro(String? text, String label) {
  final value = parseDecimal(text);
  if (value == null ||
      value < MealLimits.macroGramsMin ||
      value > MealLimits.macroGramsMax) {
    return 'Enter $label from 0 to 1,000 g.';
  }
  return null;
}

String? validateMealFiber(String? text) {
  final trimmed = (text ?? '').trim();
  if (trimmed.isEmpty) return null;
  final value = parseDecimal(trimmed);
  if (value == null ||
      value < MealLimits.macroGramsMin ||
      value > MealLimits.macroGramsMax) {
    return 'Enter fiber from 0 to 1,000 g.';
  }
  return null;
}
