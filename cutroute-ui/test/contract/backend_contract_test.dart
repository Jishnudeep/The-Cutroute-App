import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/features/cardio/cardio_models.dart';
import 'package:cutroute/features/nutrition/nutrition_models.dart';
import 'package:cutroute/features/profile/profile_models.dart';
import 'package:cutroute/features/reviews/review_models.dart';

String _readCommonPy() {
  final candidates = [
    File('../backend/schemas/common.py'),
    File('backend/schemas/common.py'),
  ];
  for (final file in candidates) {
    if (file.existsSync()) {
      return file.readAsStringSync().replaceAll('\r\n', '\n');
    }
  }
  fail(
    'Could not locate backend/schemas/common.py from ${Directory.current.path}',
  );
}

num _extractPythonConstant(String source, String name) {
  final match = RegExp(
    '^$name\\s*:\\s*(?:int|float)\\s*=\\s*([0-9]+(?:\\.[0-9]+)?)',
    multiLine: true,
  ).firstMatch(source);
  if (match == null) {
    fail('Missing constant $name in backend/schemas/common.py');
  }
  return num.parse(match.group(1)!);
}

List<String> _extractPythonStrEnum(String source, String className) {
  final classMatch = RegExp(
    'class\\s+$className\\(StrEnum\\):\\s*\\n((?:[ \\t]+.+\\n?)*)',
  ).firstMatch(source);
  if (classMatch == null) {
    fail('Missing StrEnum $className in backend/schemas/common.py');
  }
  final body = classMatch.group(1)!;
  return RegExp(
    r'^\s+[A-Z0-9_]+\s*=\s*"([^"]+)"',
    multiLine: true,
  ).allMatches(body).map((m) => m.group(1)!).toList();
}

void main() {
  late String commonPy;

  setUpAll(() {
    commonPy = _readCommonPy();
  });

  group('Python <-> Dart contract (backend/schemas/common.py)', () {
    test('closed lists match in values and order', () {
      expect(
        MealType.values.map((e) => e.wire).toList(),
        _extractPythonStrEnum(commonPy, 'MealType'),
      );
      expect(
        MealSource.values.map((e) => e.wire).toList(),
        _extractPythonStrEnum(commonPy, 'MealSource'),
      );
      expect(
        CardioType.values.map((e) => e.wire).toList(),
        _extractPythonStrEnum(commonPy, 'CardioType'),
      );
      expect(
        CardioIntensity.values.map((e) => e.wire).toList(),
        _extractPythonStrEnum(commonPy, 'Intensity'),
      );
      expect(
        ReviewType.values.map((e) => e.wire).toList(),
        _extractPythonStrEnum(commonPy, 'ReviewType'),
      );
      expect(
        Gender.values.map((e) => e.wire).toList(),
        _extractPythonStrEnum(commonPy, 'Gender'),
      );
      expect(
        ProfileGoal.values.map((e) => e.wire).toList(),
        _extractPythonStrEnum(commonPy, 'Goal'),
      );
      expect(
        ProfileActivityLevel.values.map((e) => e.wire).toList(),
        _extractPythonStrEnum(commonPy, 'ActivityLevel'),
      );
    });

    test('profile numeric limits match', () {
      expect(ProfileLimits.ageMin, _extractPythonConstant(commonPy, 'AGE_MIN'));
      expect(ProfileLimits.ageMax, _extractPythonConstant(commonPy, 'AGE_MAX'));
      expect(
        ProfileLimits.heightCmMin,
        _extractPythonConstant(commonPy, 'HEIGHT_CM_MIN'),
      );
      expect(
        ProfileLimits.heightCmMax,
        _extractPythonConstant(commonPy, 'HEIGHT_CM_MAX'),
      );
      expect(
        ProfileLimits.weightKgMin,
        _extractPythonConstant(commonPy, 'WEIGHT_KG_MIN'),
      );
      expect(
        ProfileLimits.weightKgMax,
        _extractPythonConstant(commonPy, 'WEIGHT_KG_MAX'),
      );
    });

    test('nutrition, steps, and cardio numeric limits match', () {
      expect(
        MealLimits.nameMaxLength,
        _extractPythonConstant(commonPy, 'NAME_MAX'),
      );
      expect(
        MealLimits.caloriesMin,
        _extractPythonConstant(commonPy, 'MEAL_CALORIES_MIN'),
      );
      expect(
        MealLimits.caloriesMax,
        _extractPythonConstant(commonPy, 'MEAL_CALORIES_MAX'),
      );
      expect(
        MealLimits.macroGramsMin,
        _extractPythonConstant(commonPy, 'MACRO_GRAMS_MIN'),
      );
      expect(
        MealLimits.macroGramsMax,
        _extractPythonConstant(commonPy, 'MACRO_GRAMS_MAX'),
      );

      expect(
        CardioLimits.stepsMin,
        _extractPythonConstant(commonPy, 'STEPS_MIN'),
      );
      expect(
        CardioLimits.stepsMax,
        _extractPythonConstant(commonPy, 'STEPS_MAX'),
      );
      expect(
        CardioLimits.durationMinutesMin,
        _extractPythonConstant(commonPy, 'CARDIO_DURATION_MIN'),
      );
      expect(
        CardioLimits.durationMinutesMax,
        _extractPythonConstant(commonPy, 'CARDIO_DURATION_MAX'),
      );
      expect(
        CardioLimits.caloriesMin,
        _extractPythonConstant(commonPy, 'CARDIO_CALORIES_MIN'),
      );
      expect(
        CardioLimits.caloriesMax,
        _extractPythonConstant(commonPy, 'CARDIO_CALORIES_MAX'),
      );
      expect(
        CardioLimits.distanceKmMin,
        _extractPythonConstant(commonPy, 'CARDIO_DISTANCE_KM_MIN'),
      );
      expect(
        CardioLimits.distanceKmMax,
        _extractPythonConstant(commonPy, 'CARDIO_DISTANCE_KM_MAX'),
      );
    });
  });
}
