import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/widgets/metric_charts.dart';
import 'package:cutroute/features/nutrition/food_progress_logic.dart';
import 'package:cutroute/features/nutrition/nutrition_models.dart';
import 'package:cutroute/features/profile/profile_models.dart';

DailyMealTotal _day(
  String wireDate, {
  int calories = 2000,
  double protein = 160,
  double carbs = 200,
  double fat = 60,
  double? fiber,
  int meals = 3,
  int fiberMeals = 0,
}) {
  final parts = wireDate.split('-');
  return DailyMealTotal(
    date: DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    ),
    calories: calories,
    proteinG: protein,
    carbsG: carbs,
    fatG: fat,
    fiberG: fiber,
    mealCount: meals,
    fiberMealCount: fiberMeals,
  );
}

void main() {
  group('foodDailyQueryDays', () {
    test('covers Monday 51 weeks before this week Monday through today', () {
      // 2026-12-22 is Tuesday -> this week's Monday is 2026-12-21
      // 51 weeks earlier is 2025-12-29 -> 51 * 7 + 2 = 359 days
      expect(foodDailyQueryDays(DateTime(2026, 12, 22)), 359);

      // Monday: 2026-12-21 -> 51 * 7 + 1 = 358 days
      expect(foodDailyQueryDays(DateTime(2026, 12, 21)), 358);

      // Sunday: 2026-12-27 -> 51 * 7 + 7 = 364 days
      expect(foodDailyQueryDays(DateTime(2026, 12, 27)), 364);
    });
  });

  group('computeFoodLast7Summary', () {
    test('excludes today and future days, averages over logged days only', () {
      final today = DateTime(2026, 12, 22);
      final days = [
        // 8 days before today: outside window
        _day('2026-12-14', calories: 5000, protein: 400),
        // Inside [2026-12-15 .. 2026-12-21] (2 logged days, 5 gaps)
        _day(
          '2026-12-16',
          calories: 2000,
          protein: 150,
          carbs: 180,
          fat: 55,
          fiber: 20,
          meals: 3,
          fiberMeals: 2,
        ),
        _day(
          '2026-12-21',
          calories: 2200,
          protein: 190,
          carbs: 220,
          fat: 65,
          fiber: null,
          meals: 2,
          fiberMeals: 0,
        ),
        // Today: must be ignored
        _day(
          '2026-12-22',
          calories: 900,
          protein: 60,
          fiber: 10,
          meals: 1,
          fiberMeals: 1,
        ),
        // Future: must be ignored
        _day('2026-12-23', calories: 4000, protein: 300),
      ];

      final summary = computeFoodLast7Summary(days, today)!;
      expect(summary.daysLogged, 2);
      expect(summary.avgCalories, 2100);
      expect(summary.avgProteinG, 170);
      expect(summary.avgCarbsG, 200);
      expect(summary.avgFatG, 60);
      // Fiber is averaged over days that have at least one meal with fiber (1 day here).
      expect(summary.avgFiberG, 20);
      expect(summary.totalMeals, 5);
      expect(summary.fiberMeals, 2);
    });

    test('returns null when only today has meals or window is empty', () {
      final today = DateTime(2026, 12, 22);
      expect(computeFoodLast7Summary([], today), isNull);
      expect(
        computeFoodLast7Summary([_day('2026-12-22', calories: 1800)], today),
        isNull,
      );
    });

    test('midnight shift moves yesterday into the 7-day window', () {
      final beforeMidnight = DateTime(2026, 12, 21, 23, 59);
      final afterMidnight = DateTime(2026, 12, 22, 0, 1);
      final days = [
        _day('2026-12-14', calories: 1800, protein: 140),
        _day('2026-12-21', calories: 2500, protein: 200),
      ];

      final sBefore = computeFoodLast7Summary(days, beforeMidnight)!;
      expect(sBefore.daysLogged, 1);
      expect(sBefore.avgCalories, 1800);

      final sAfter = computeFoodLast7Summary(days, afterMidnight)!;
      expect(sAfter.daysLogged, 1);
      expect(sAfter.avgCalories, 2500);
    });
  });

  group('wording helpers', () {
    test('over, under, on target, and no calorie target', () {
      expect(
        formatHeroCaloriesSubtitle(2110, 2100),
        'a day over the last 7 days, 10 over target',
      );
      expect(
        formatHeroCaloriesSubtitle(1950, 2100),
        'a day over the last 7 days, 150 under target',
      );
      expect(
        formatHeroCaloriesSubtitle(2100, 2100),
        'a day over the last 7 days, on target',
      );
      expect(
        formatHeroCaloriesSubtitle(2100, null),
        'a day over the last 7 days',
      );
      expect(
        formatHeroCaloriesSubtitle(3250, 2100),
        'a day over the last 7 days, 1,150 over target',
      );
    });

    test('fiber subtitle handles plural, singular, and no fiber', () {
      const none = FoodLast7Summary(
        daysLogged: 2,
        avgCalories: 2000,
        avgProteinG: 150,
        avgCarbsG: 200,
        avgFatG: 60,
        avgFiberG: null,
        totalMeals: 6,
        fiberMeals: 0,
      );
      expect(formatFiberSubtitle(none), 'No meals had fiber filled in');

      const singular = FoodLast7Summary(
        daysLogged: 1,
        avgCalories: 2000,
        avgProteinG: 150,
        avgCarbsG: 200,
        avgFatG: 60,
        avgFiberG: 12,
        totalMeals: 1,
        fiberMeals: 1,
      );
      expect(
        formatFiberSubtitle(singular),
        'from the 1 of 1 meal with fiber filled in',
      );

      const plural = FoodLast7Summary(
        daysLogged: 6,
        avgCalories: 2110,
        avgProteinG: 175,
        avgCarbsG: 204,
        avgFatG: 63,
        avgFiberG: 24,
        totalMeals: 23,
        fiberMeals: 17,
      );
      expect(
        formatFiberSubtitle(plural),
        'from the 17 of 23 meals with fiber filled in',
      );
    });

    test('hasAnyTargets detects all-null vs partial', () {
      expect(hasAnyTargets(null), isFalse);
      expect(hasAnyTargets(const Profile()), isFalse);
      expect(hasAnyTargets(const Profile(dailyProteinTargetG: 180)), isTrue);
    });
  });

  group('buildFoodChartSlots', () {
    test(
      '4 weeks produces 28 daily slots ending yesterday with gaps and last 7 highlighted',
      () {
        final today = DateTime(2026, 12, 22);
        final days = [
          _day('2026-11-24', calories: 2000),
          _day('2026-12-15', calories: 2100),
          _day('2026-12-21', calories: 2300),
          // Today excluded
          _day('2026-12-22', calories: 500),
        ];

        final slots = buildFoodChartSlots(
          allDays: days,
          today: today,
          range: FoodRange.weeks4,
          selector: (d) => d.calories.toDouble(),
        );

        expect(slots.length, 28);
        expect(slots.first.date, DateTime(2026, 11, 24));
        expect(slots.last.date, DateTime(2026, 12, 21));
        expect(slots.first.value, 2000);
        expect(slots.first.highlighted, isFalse);
        expect(slots[1].value, isNull); // gap
        expect(slots[20].highlighted, isFalse);
        expect(slots[21].date, DateTime(2026, 12, 15));
        expect(slots[21].highlighted, isTrue);
        expect(slots[21].value, 2100);
        expect(slots[27].highlighted, isTrue);
        expect(slots[27].value, 2300);
      },
    );

    test('12 weeks and 1 year group Monday-to-Sunday across a year boundary', () {
      // 2027-01-06 is Wednesday; this week starts Monday 2027-01-04.
      // Last full week is 2026-12-28 .. 2027-01-03 (crosses year boundary!).
      final today = DateTime(2027, 1, 6);
      final days = [
        // Week 2026-12-28 .. 2027-01-03 (last full week)
        _day('2026-12-29', calories: 2000),
        _day('2027-01-02', calories: 2200),
        // Current week 2027-01-04 .. (Mon & Tue only; Wed is today -> excluded)
        _day('2027-01-04', calories: 1900),
        _day('2027-01-05', calories: 2100),
        _day('2027-01-06', calories: 400),
      ];

      final slots12 = buildFoodChartSlots(
        allDays: days,
        today: today,
        range: FoodRange.weeks12,
        selector: (d) => d.calories.toDouble(),
      );
      expect(slots12.length, 12);
      expect(slots12.last.date, DateTime(2027, 1, 4));
      expect(slots12.last.highlighted, isFalse);
      expect(slots12.last.value, 2000); // avg(1900, 2100), today excluded
      expect(slots12[10].date, DateTime(2026, 12, 28));
      expect(slots12[10].highlighted, isTrue);
      expect(slots12[10].value, 2100); // avg(2000, 2200) across year boundary
      expect(slots12[9].value, isNull); // gap week

      final slotsYear = buildFoodChartSlots(
        allDays: days,
        today: today,
        range: FoodRange.year1,
        selector: (d) => d.calories.toDouble(),
      );
      expect(slotsYear.length, 52);
      expect(slotsYear.last.date, DateTime(2027, 1, 4));
      expect(slotsYear[50].date, DateTime(2026, 12, 28));
      expect(slotsYear[50].highlighted, isTrue);
    });

    test('on Monday, current week has no past days and is a gap', () {
      final monday = DateTime(2026, 12, 21);
      final days = [
        _day('2026-12-20', calories: 2400), // Sunday of last full week
        _day('2026-12-21', calories: 800), // Today (Monday) -> excluded
      ];

      final slots = buildFoodChartSlots(
        allDays: days,
        today: monday,
        range: FoodRange.weeks12,
        selector: (d) => d.calories.toDouble(),
      );
      expect(slots.last.date, monday);
      expect(slots.last.value, isNull);
      expect(slots[10].date, DateTime(2026, 12, 14));
      expect(slots[10].value, 2400);
      expect(slots[10].highlighted, isTrue);
    });
  });

  group('buildFoodChartSemanticLabel', () {
    test('includes metric, range, logged count, average, latest, target', () {
      final slots = [
        MetricBarSlot(
          date: DateTime(2026, 12, 1),
          value: 2000,
          highlighted: false,
        ),
        MetricBarSlot(
          date: DateTime(2026, 12, 2),
          value: null,
          highlighted: false,
        ),
        MetricBarSlot(
          date: DateTime(2026, 12, 3),
          value: 2200,
          highlighted: true,
        ),
      ];
      expect(
        buildFoodChartSemanticLabel(
          metricName: 'Calories',
          range: FoodRange.weeks4,
          slots: slots,
          target: 2100,
          unit: 'kcal',
        ),
        'Calories, 4 weeks, 2 days logged, average 2,100 kcal, latest 2,200 kcal, target 2,100 kcal.',
      );
      expect(
        buildFoodChartSemanticLabel(
          metricName: 'Protein',
          range: FoodRange.weeks12,
          slots: slots,
          target: null,
          unit: 'g',
        ),
        'Protein, 12 weeks, 2 weeks logged, average 2,100 g, latest 2,200 g.',
      );
    });
  });
}
