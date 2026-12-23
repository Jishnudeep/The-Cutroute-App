import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/features/nutrition/nutrition_logic.dart';
import 'package:cutroute/features/nutrition/nutrition_models.dart';
import 'package:cutroute/features/profile/profile_models.dart';
import 'package:cutroute/features/today/today_logic.dart';

DailySummary _summary({
  String date = '2026-12-15',
  int? calTarget = 2100,
  int? proTarget = 180,
  int? carbsTarget = 210,
  int? fatTarget = 60,
  bool includeTargets = true,
  int eatenCal = 1460,
  double eatenPro = 118,
  double eatenCarbs = 151,
  double eatenFat = 43,
  bool cardioAddsToBudget = false,
  int cardioKcal = 0,
}) {
  return DailySummary(
    date: date,
    targets: includeTargets
        ? MealTargets(
            dailyCalorieTarget: calTarget,
            dailyProteinTargetG: proTarget,
            dailyCarbsTargetG: carbsTarget,
            dailyFatTargetG: fatTarget,
          )
        : null,
    consumed: MealConsumed(
      calories: eatenCal,
      proteinG: eatenPro,
      carbsG: eatenCarbs,
      fatG: eatenFat,
      fiberG: 0,
      mealCount: 3,
      fiberMealCount: 0,
    ),
    cardioAddsToBudget: cardioAddsToBudget,
    cardioKcal: cardioKcal,
  );
}

void main() {
  group('DailySummary JSON parsing', () {
    test('missing cardio fields default to setting off and 0 kcal', () {
      final parsed = DailySummary.fromJson({
        'date': '2026-12-15',
        'targets': {
          'daily_calorie_target': 2100,
          'daily_protein_target_g': 180,
          'daily_carbs_target_g': 210,
          'daily_fat_target_g': 60,
        },
        'consumed': {
          'calories': 500,
          'protein_g': 40,
          'carbs_g': 50,
          'fat_g': 15,
          'fiber_g': 5,
        },
      });
      expect(parsed.cardioAddsToBudget, isFalse);
      expect(parsed.cardioKcal, 0);
    });

    test('reads cardio_adds_to_budget and cardio_kcal when sent', () {
      final parsed = DailySummary.fromJson({
        'date': '2026-12-15',
        'targets': null,
        'consumed': {
          'calories': 0,
          'protein_g': 0,
          'carbs_g': 0,
          'fat_g': 0,
          'fiber_g': 0,
        },
        'cardio_adds_to_budget': true,
        'cardio_kcal': 140,
      });
      expect(parsed.cardioAddsToBudget, isTrue);
      expect(parsed.cardioKcal, 140);
    });
  });

  group('computeDailyCalorieBudget', () {
    test('returns null when no calorie target', () {
      expect(
        computeDailyCalorieBudget(_summary(includeTargets: false)),
        isNull,
      );
      expect(computeDailyCalorieBudget(_summary(calTarget: null)), isNull);
    });

    test('normal day with setting off ignores cardio_kcal', () {
      final budget = computeDailyCalorieBudget(
        _summary(
          calTarget: 2100,
          eatenCal: 1460,
          cardioAddsToBudget: false,
          cardioKcal: 200,
        ),
      )!;
      expect(budget.budget, 2100);
      expect(budget.includesCardio, isFalse);
      expect(budget.cardioNote, isNull);
      expect(budget.isOver, isFalse);
      expect(budget.diff, 640);
    });

    test('setting on with 0 cardio adds nothing and shows no line', () {
      final budget = computeDailyCalorieBudget(
        _summary(
          calTarget: 2100,
          eatenCal: 1460,
          cardioAddsToBudget: true,
          cardioKcal: 0,
        ),
      )!;
      expect(budget.budget, 2100);
      expect(budget.includesCardio, isFalse);
      expect(budget.cardioNote, isNull);
      expect(budget.diff, 640);
    });

    test('setting on with cardio adds to budget and builds note', () {
      final budget = computeDailyCalorieBudget(
        _summary(
          calTarget: 2100,
          eatenCal: 1460,
          cardioAddsToBudget: true,
          cardioKcal: 140,
        ),
      )!;
      expect(budget.budget, 2240);
      expect(budget.includesCardio, isTrue);
      expect(budget.cardioNote, 'includes 140 kcal from cardio');
      expect(budget.isOver, isFalse);
      expect(budget.diff, 780);
    });

    test('over budget reports excess against effective budget', () {
      final budget = computeDailyCalorieBudget(
        _summary(
          calTarget: 2100,
          eatenCal: 2360,
          cardioAddsToBudget: true,
          cardioKcal: 140,
        ),
      )!;
      expect(budget.budget, 2240);
      expect(budget.isOver, isTrue);
      expect(budget.diff, 120);
      expect(budget.share, 1.0);
    });
  });

  group('buildTodayStatusCardData', () {
    test('normal day figures and semantics', () {
      final data = buildTodayStatusCardData(_summary())!;
      expect(data.calories.primary, '640');
      expect(data.calories.secondary, 'kcal left of 2,100');
      expect(data.calories.note, isNull);
      expect(data.calories.share, closeTo(1460 / 2100, 0.001));
      expect(data.calories.semanticsLabel, '640 kcal left of 2,100');

      expect(data.protein.primary, '62 g');
      expect(data.protein.secondary, 'protein left of 180\u00A0g');
      expect(data.protein.share, closeTo(118 / 180, 0.001));
      expect(data.protein.semanticsLabel, '62 g protein left of 180 g');

      expect(data.carbs.label, 'Carbs 151 of 210\u00A0g');
      expect(data.carbs.share, closeTo(151 / 210, 0.001));
      expect(data.fat.label, 'Fat 43 of 60\u00A0g');
      expect(data.fat.share, closeTo(43 / 60, 0.001));
    });

    test('over calories and over protein', () {
      final data = buildTodayStatusCardData(
        _summary(
          eatenCal: 2220,
          eatenPro: 192,
          cardioAddsToBudget: true,
          cardioKcal: 0,
        ),
      )!;
      expect(data.calories.primary, '120');
      expect(data.calories.secondary, 'kcal over your 2,100');
      expect(data.calories.share, 1.0);
      expect(data.calories.semanticsLabel, '120 kcal over your 2,100');

      expect(data.protein.primary, '12 g');
      expect(data.protein.secondary, 'protein over your 180\u00A0g');
      expect(data.protein.share, 1.0);
      expect(data.protein.semanticsLabel, '12 g protein over your 180 g');
    });

    test('cardio included appears in calories note and semantics sentence', () {
      final data = buildTodayStatusCardData(
        _summary(cardioAddsToBudget: true, cardioKcal: 140),
      )!;
      expect(data.calories.primary, '780');
      expect(data.calories.secondary, 'kcal left of 2,240');
      expect(data.calories.note, 'includes 140\u00A0kcal from cardio');
      expect(
        data.calories.semanticsLabel,
        '780 kcal left of 2,240, includes 140 kcal from cardio',
      );
    });

    test('missing single macro target shows amount eaten with no bar', () {
      final data = buildTodayStatusCardData(
        _summary(proTarget: null, carbsTarget: null, fatTarget: 60),
      )!;
      expect(data.protein.primary, '118 g');
      expect(data.protein.secondary, 'protein eaten');
      expect(data.protein.share, isNull);
      expect(data.carbs.label, 'Carbs 151\u00A0g');
      expect(data.carbs.share, isNull);
      expect(data.fat.label, 'Fat 43 of 60\u00A0g');
      expect(data.fat.share, isNotNull);
    });

    test('returns null when calorie target is missing', () {
      expect(buildTodayStatusCardData(_summary(calTarget: null)), isNull);
    });

    test('past day below target says under your and updates semantics', () {
      final data = buildTodayStatusCardData(
        _summary(
          eatenCal: 1240,
          eatenPro: 78,
          cardioAddsToBudget: true,
          cardioKcal: 140,
        ),
        isPastDay: true,
      )!;
      expect(data.calories.primary, '1,000');
      expect(data.calories.secondary, 'kcal under your 2,240');
      expect(data.calories.note, 'includes 140\u00A0kcal from cardio');
      expect(
        data.calories.semanticsLabel,
        '1,000 kcal under your 2,240, includes 140 kcal from cardio',
      );
      expect(data.protein.primary, '102 g');
      expect(data.protein.secondary, 'protein under your 180\u00A0g');
      expect(data.protein.semanticsLabel, '102 g protein under your 180 g');
    });

    test('past day above target keeps over your wording', () {
      final data = buildTodayStatusCardData(
        _summary(eatenCal: 2220, eatenPro: 192),
        isPastDay: true,
      )!;
      expect(data.calories.primary, '120');
      expect(data.calories.secondary, 'kcal over your 2,100');
      expect(data.calories.semanticsLabel, '120 kcal over your 2,100');
      expect(data.protein.primary, '12 g');
      expect(data.protein.secondary, 'protein over your 180\u00A0g');
      expect(data.protein.semanticsLabel, '12 g protein over your 180 g');
    });

    test(
      'past day on target (including values rounding to target) says on target',
      () {
        for (final protein in [180.0, 179.96, 180.04]) {
          final data = buildTodayStatusCardData(
            _summary(eatenCal: 2100, eatenPro: protein),
            isPastDay: true,
          )!;
          expect(data.calories.primary, '0');
          expect(data.calories.secondary, 'on target');
          expect(data.calories.semanticsLabel, '0 on target');
          expect(data.protein.primary, '0 g');
          expect(data.protein.secondary, 'on target');
          expect(data.protein.semanticsLabel, '0 g on target');
        }
      },
    );
  });

  group('header title, limits and avatar initial', () {
    final today = DateTime(2026, 12, 17);

    test('formats Today, Yesterday, and Mon 15 Dec', () {
      expect(formatTodayHeaderTitle(today, today), 'Today');
      expect(
        formatTodayHeaderTitle(DateTime(2026, 12, 16), today),
        'Yesterday',
      );
      expect(
        formatTodayHeaderTitle(DateTime(2026, 12, 14), today),
        'Mon 14 Dec',
      );
      expect(
        formatTodayHeaderTitle(DateTime(2026, 12, 15), today),
        'Tue 15 Dec',
      );
    });

    test('arrow limits allow today and 29 days before', () {
      expect(canGoNextDay(today, today), isFalse);
      expect(canGoNextDay(DateTime(2026, 12, 16), today), isTrue);
      expect(canGoPreviousDay(DateTime(2026, 11, 19), today), isTrue);
      expect(canGoPreviousDay(DateTime(2026, 11, 18), today), isFalse);
    });

    test('avatar initial prefers name then email then null', () {
      expect(
        profileAvatarInitial(
          const Profile(name: '  jishnu ', email: 'a@test.com'),
        ),
        'J',
      );
      expect(
        profileAvatarInitial(const Profile(name: '  ', email: 'maya@test.com')),
        'M',
      );
      expect(profileAvatarInitial(const Profile(email: '  ')), isNull);
      expect(profileAvatarInitial(null), isNull);
    });
  });

  group('buildTodayWeekStrip', () {
    test('builds 7 days ending today with logged marks and semantics', () {
      final today = DateTime(2026, 12, 15); // Tuesday
      final selected = DateTime(2026, 12, 14); // Monday
      final strip = buildTodayWeekStrip(
        today: today,
        selectedDay: selected,
        dailyTotals: [
          DailyMealTotal(
            date: DateTime(2026, 12, 14),
            calories: 2000,
            proteinG: 150,
            carbsG: 200,
            fatG: 60,
            mealCount: 3,
            fiberMealCount: 0,
          ),
          DailyMealTotal(
            date: DateTime(2026, 12, 15),
            calories: 0,
            proteinG: 0,
            carbsG: 0,
            fatG: 0,
            mealCount: 0,
            fiberMealCount: 0,
          ),
        ],
      );
      expect(strip.length, 7);
      expect(strip.first.date, DateTime(2026, 12, 9));
      expect(strip.first.weekdayLetter, 'W');
      expect(strip.last.date, DateTime(2026, 12, 15));
      expect(strip.last.weekdayLetter, 'T');

      final monday = strip[5];
      expect(monday.isSelected, isTrue);
      expect(monday.hasFoodLogged, isTrue);
      expect(monday.semanticsLabel, 'Monday 14 December, food logged');

      final tuesday = strip[6];
      expect(tuesday.isSelected, isFalse);
      expect(tuesday.hasFoodLogged, isFalse);
      expect(tuesday.semanticsLabel, 'Tuesday 15 December, no food logged');
    });
  });
}
