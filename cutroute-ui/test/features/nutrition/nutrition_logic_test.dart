import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/features/nutrition/nutrition_logic.dart';
import 'package:cutroute/features/nutrition/nutrition_models.dart';
import 'package:cutroute/features/nutrition/nutrition_validation.dart';

Meal _meal({
  String id = 'm1',
  String name = 'Oats',
  int calories = 400,
  double? proteinG = 24.0,
  double? carbsG = 50.0,
  double? fatG = 10.0,
  double? fiberG = 6.0,
  MealType? mealType = MealType.breakfast,
  String date = '2026-12-14',
  MealSource? source = MealSource.manual,
}) {
  return Meal(
    id: id,
    userId: 'u1',
    name: name,
    calories: calories,
    proteinG: proteinG,
    carbsG: carbsG,
    fatG: fatG,
    fiberG: fiberG,
    mealType: mealType,
    date: date,
    source: source,
    createdAt: DateTime.utc(2026, 12, 14, 8),
    updatedAt: DateTime.utc(2026, 12, 14, 8),
  );
}

void main() {
  group('MealLimits and closed lists', () {
    test('MealLimits match backend/schemas/common.py', () {
      expect(MealLimits.nameMaxLength, 100);
      expect(MealLimits.caloriesMin, 0);
      expect(MealLimits.caloriesMax, 5000);
      expect(MealLimits.macroGramsMin, 0.0);
      expect(MealLimits.macroGramsMax, 1000.0);
    });

    test('MealType wires and labels match backend', () {
      expect(MealType.values.map((t) => t.wire).toList(), [
        'breakfast',
        'lunch',
        'snack',
        'dinner',
        'beverage',
      ]);
      expect(MealType.beverage.formLabel, 'Drink');
      expect(MealType.beverage.headingLabel, 'Drinks');
    });

    test(
      'Meal.fromJson handles unknown or null meal_type without crashing or aliasing',
      () {
        final unknown = Meal.fromJson({
          'id': 'm1',
          'user_id': 'u1',
          'name': 'Mystery',
          'calories': 200,
          'meal_type': 'brunch',
          'date': '2026-12-14',
          'source': 'manual',
          'created_at': '2026-12-14T10:00:00Z',
          'updated_at': '2026-12-14T10:00:00Z',
        });
        expect(unknown.mealType, isNull);
        expect(unknown.proteinG, isNull);

        final nullType = Meal.fromJson({
          'id': 'm2',
          'user_id': 'u1',
          'name': 'Legacy',
          'calories': 150,
          'meal_type': null,
          'date': '2026-12-14',
          'source': null,
          'created_at': '2026-12-14T10:00:00Z',
          'updated_at': '2026-12-14T10:00:00Z',
        });
        expect(nullType.mealType, isNull);
        expect(nullType.source, isNull);
      },
    );
  });

  group('MealDraft normalization, create and partial update', () {
    test(
      'trims name and rounds macros to 1 decimal before sending and comparing',
      () {
        final draft = MealDraft(
          id: 'uuid-1',
          name: '  Protein Oats  ',
          calories: 420,
          proteinG: 20.16,
          carbsG: 45.14,
          fatG: 8.96,
          fiberG: null,
          mealType: MealType.breakfast,
          date: '2026-12-14',
          source: MealSource.manual,
        );

        final createJson = draft.toCreateJson();
        expect(createJson['name'], 'Protein Oats');
        expect(createJson['protein_g'], 20.2);
        expect(createJson['carbs_g'], 45.1);
        expect(createJson['fat_g'], 9.0);
        expect(createJson.containsKey('fiber_g'), isTrue);
        expect(createJson['fiber_g'], isNull);

        final serverMeal = _meal(
          id: 'uuid-1',
          name: 'Protein Oats',
          calories: 420,
          proteinG: 20.2,
          carbsG: 45.1,
          fatG: 9.0,
          fiberG: null,
        );
        expect(draft.matchesCreatedMeal(serverMeal), isTrue);
      },
    );

    test(
      'toUpdateJson sends only changed fields, clears fiber with null, and omits source',
      () {
        final original = _meal(
          name: 'Oats',
          calories: 400,
          proteinG: 24.0,
          carbsG: 50.0,
          fatG: 10.0,
          fiberG: 6.0,
          mealType: MealType.breakfast,
          date: '2026-12-14',
          source: MealSource.photo,
        );

        final unchanged = MealDraft(
          id: original.id,
          name: ' Oats ',
          calories: 400,
          proteinG: 24.0,
          carbsG: 50.0,
          fatG: 10.0,
          fiberG: 6.0,
          mealType: MealType.breakfast,
          date: '2026-12-14',
          source: MealSource.manual,
        );
        expect(unchanged.toUpdateJson(original), isEmpty);

        final edited = MealDraft(
          id: original.id,
          name: 'Oats',
          calories: 450,
          proteinG: 24.0,
          carbsG: 50.0,
          fatG: 10.0,
          fiberG: null,
          mealType: MealType.breakfast,
          date: '2026-12-14',
          source: MealSource.manual,
        );
        final patch = edited.toUpdateJson(original);
        expect(patch, {'calories': 450, 'fiber_g': null});
        expect(patch.containsKey('source'), isFalse);
        expect(patch.containsKey('id'), isFalse);
      },
    );
  });

  group('Validation limits', () {
    test('name validation enforces 1 to 100 trimmed characters', () {
      expect(validateMealName(''), isNotNull);
      expect(validateMealName('   '), isNotNull);
      expect(validateMealName('A'), isNull);
      expect(validateMealName('x' * 100), isNull);
      expect(validateMealName('x' * 101), isNotNull);
    });

    test('calories validation enforces whole number 0 to 5000', () {
      expect(validateMealCalories(''), 'Enter calories from 0 to 5,000.');
      expect(validateMealCalories('-1'), 'Enter calories from 0 to 5,000.');
      expect(validateMealCalories('5001'), 'Enter calories from 0 to 5,000.');
      expect(validateMealCalories('400.5'), 'Enter calories from 0 to 5,000.');
      expect(validateMealCalories('0'), isNull);
      expect(validateMealCalories('5000'), isNull);
    });

    test('macro validation enforces 0 to 1000 with comma or dot', () {
      expect(validateMealMacro('', 'protein'), isNotNull);
      expect(validateMealMacro('-0.1', 'protein'), isNotNull);
      expect(validateMealMacro('1000.1', 'carbs'), isNotNull);
      expect(validateMealMacro('NaN', 'fat'), isNotNull);
      expect(validateMealMacro('0', 'protein'), isNull);
      expect(validateMealMacro('20,5', 'carbs'), isNull);
      expect(validateMealMacro('1000', 'fat'), isNull);
    });

    test(
      'fiber validation allows empty and enforces 0 to 1000 when provided',
      () {
        expect(validateMealFiber(''), isNull);
        expect(validateMealFiber('   '), isNull);
        expect(validateMealFiber('-0.1'), isNotNull);
        expect(validateMealFiber('1000.1'), isNotNull);
        expect(validateMealFiber('0'), isNull);
        expect(validateMealFiber('12,4'), isNull);
        expect(validateMealFiber('1000'), isNull);
      },
    );
  });

  group('Advisory macro mismatch hint', () {
    test(
      'returns hint when gap is >= 15% of entered calories AND >= 25 kcal',
      () {
        expect(
          macroCalorieMismatchHint(
            calories: 400,
            proteinG: 40,
            carbsG: 60,
            fatG: 26.67,
          ),
          'These amounts add up to about 640 kcal. You entered 400. Worth a quick check.',
        );
        // Exactly 15% of 1000 = 150 (>= 25)
        expect(
          macroCalorieMismatchHint(
            calories: 1000,
            proteinG: 100,
            carbsG: 100,
            fatG: 38.9, // 400 + 400 + 350.1 = 1150.1
          ),
          isNotNull,
        );
      },
    );

    test('returns null when either threshold is not met', () {
      // 124 vs 100: 24% >= 15%, but gap 24 < 25 kcal
      expect(
        macroCalorieMismatchHint(
          calories: 100,
          proteinG: 10,
          carbsG: 21,
          fatG: 0,
        ),
        isNull,
      );
      // 1149 vs 1000: gap 149 >= 25, but 14.9% < 15%
      expect(
        macroCalorieMismatchHint(
          calories: 1000,
          proteinG: 100,
          carbsG: 100,
          fatG: 38.7, // 400 + 400 + 348.3 = 1148.3
        ),
        isNull,
      );
    });

    test('handles 0 entered calories with >= 25 kcal vs < 25 kcal', () {
      expect(
        macroCalorieMismatchHint(
          calories: 0,
          proteinG: 5,
          carbsG: 1.25,
          fatG: 0,
        ),
        'These amounts add up to about 25 kcal. You entered 0. Worth a quick check.',
      );
      expect(
        macroCalorieMismatchHint(calories: 0, proteinG: 6, carbsG: 0, fatG: 0),
        isNull,
      );
    });
  });

  group('Dates, suggested meal type, grouping and progress', () {
    test(
      'formatWireDate and stepCalendarDay avoid UTC shifts and DST skips',
      () {
        expect(formatWireDate(DateTime(2026, 12, 8)), '2026-12-08');
        expect(stepCalendarDay(DateTime(2026, 3, 9), -1), DateTime(2026, 3, 8));
        expect(stepCalendarDay(DateTime(2026, 3, 8), -1), DateTime(2026, 3, 7));
        expect(
          stepCalendarDay(DateTime(2026, 11, 1), 1),
          DateTime(2026, 11, 2),
        );
      },
    );

    test(
      'formatDayLabel formats Today, Yesterday, same year, and other year',
      () {
        final today = DateTime(2026, 12, 14);
        expect(formatDayLabel(DateTime(2026, 12, 14), today), 'Today');
        expect(formatDayLabel(DateTime(2026, 12, 13), today), 'Yesterday');
        expect(
          formatDayLabel(DateTime(2026, 12, 8), today),
          'Tuesday 8 December',
        );
        expect(
          formatDayLabel(DateTime(2025, 12, 8), today),
          'Monday 8 December 2025',
        );
      },
    );

    test('suggestedMealTypeForTime follows clock cutoffs', () {
      expect(
        suggestedMealTypeForTime(DateTime(2026, 12, 14, 10, 59)),
        MealType.breakfast,
      );
      expect(
        suggestedMealTypeForTime(DateTime(2026, 12, 14, 11, 0)),
        MealType.lunch,
      );
      expect(
        suggestedMealTypeForTime(DateTime(2026, 12, 14, 15, 59)),
        MealType.lunch,
      );
      expect(
        suggestedMealTypeForTime(DateTime(2026, 12, 14, 16, 0)),
        MealType.snack,
      );
      expect(
        suggestedMealTypeForTime(DateTime(2026, 12, 14, 17, 59)),
        MealType.snack,
      );
      expect(
        suggestedMealTypeForTime(DateTime(2026, 12, 14, 18, 0)),
        MealType.dinner,
      );
    });

    test('macroProgressShare handles zero target without dividing by zero', () {
      expect(macroProgressShare(0, 0), 0.0);
      expect(macroProgressShare(10, 0), 1.0);
      expect(macroProgressShare(75, 150), 0.5);
      expect(macroProgressShare(200, 150), 1.0);
    });

    test(
      'groupMealsForDisplay orders breakfast, lunch, snack, dinner, Drinks, Other',
      () {
        final groups = groupMealsForDisplay([
          _meal(id: '1', name: 'Tea', mealType: MealType.beverage),
          _meal(id: '2', name: 'Unknown', mealType: null),
          _meal(id: '3', name: 'Steak', mealType: MealType.dinner),
          _meal(id: '4', name: 'Eggs', mealType: MealType.breakfast),
        ]);
        expect(groups.map((g) => g.heading).toList(), [
          'Breakfast',
          'Dinner',
          'Drinks',
          'Other',
        ]);
      },
    );

    test('formatMealMacrosSubtitle omits missing macros', () {
      expect(
        formatMealMacrosSubtitle(_meal(proteinG: 24, carbsG: null, fatG: 18)),
        '24 g protein, 18 g fat',
      );
      expect(
        formatMealMacrosSubtitle(
          _meal(proteinG: null, carbsG: null, fatG: null),
        ),
        '',
      );
    });

    test(
      'formatEstimatedMealName joins dishes and cuts at whole word within 100 chars',
      () {
        expect(
          formatEstimatedMealName(['Grilled chicken', 'Brown rice']),
          'Grilled chicken, Brown rice',
        );
        final longList = [
          'Grilled chicken breast with herbs',
          'Steamed jasmine rice',
          'Roasted garlic broccoli',
          'Avocado slices',
          'Sesame dressing',
        ];
        final formatted = formatEstimatedMealName(longList);
        expect(formatted.length, lessThanOrEqualTo(100));
        expect(
          formatted,
          'Grilled chicken breast with herbs, Steamed jasmine rice, Roasted garlic broccoli, Avocado slices',
        );
        final midWordCut = formatEstimatedMealName([
          'Grilled chicken breast with herbs',
          'Steamed jasmine rice',
          'Roasted garlic broccoli',
          'Avocado slices with lime',
        ]);
        expect(midWordCut.length, lessThanOrEqualTo(100));
        expect(
          midWordCut,
          'Grilled chicken breast with herbs, Steamed jasmine rice, Roasted garlic broccoli, Avocado slices',
        );
      },
    );

    test('detectImageMimeType reads magic bytes only', () {
      expect(
        detectImageMimeType(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0])),
        'image/jpeg',
      );
      expect(
        detectImageMimeType(
          Uint8List.fromList([
            0x89,
            0x50,
            0x4E,
            0x47,
            0x0D,
            0x0A,
            0x1A,
            0x0A,
            0x00,
          ]),
        ),
        'image/png',
      );
      expect(
        detectImageMimeType(
          Uint8List.fromList([0x47, 0x49, 0x46, 0x38, 0x39, 0x61]),
        ),
        isNull,
      );
      expect(detectImageMimeType(Uint8List.fromList([0xFF, 0xD8])), isNull);
    });

    test('estimateErrorMessage handles 503, offline, timeout, 422 and 429', () {
      expect(
        estimateErrorMessage(const ApiException.server('Unavailable', 503)),
        "Estimates aren't available right now. You can still type the numbers in.",
      );
      expect(
        estimateErrorMessage(const ApiException.offline()),
        'No connection. Check your internet and try again. You can still type the numbers in.',
      );
      expect(
        estimateErrorMessage(const ApiException.timeout()),
        'That took too long. Check your connection and try again. You can still type the numbers in.',
      );
      expect(
        estimateErrorMessage(
          const ApiException.validation("We couldn't find any food in that."),
        ),
        "We couldn't find any food in that.",
      );
      expect(
        estimateErrorMessage(
          const ApiException(
            429,
            'That\'s a lot of estimates at once. Wait a minute and try again.',
          ),
        ),
        'That\'s a lot of estimates at once. Wait a minute and try again.',
      );
    });
  });
}
