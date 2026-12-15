import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/features/nutrition/meal_repository.dart';
import 'package:cutroute/features/nutrition/nutrition_models.dart';
import 'package:cutroute/features/nutrition/nutrition_providers.dart';

class _MockMealRepository extends Mock implements MealRepository {}

void main() {
  test(
    'calling captured NutritionDayController methods after invalidation returns early without throwing or hitting repository',
    () async {
      final repo = _MockMealRepository();
      when(() => repo.listForDate(any())).thenAnswer((_) async => const []);
      when(() => repo.summaryForDate(any())).thenAnswer(
        (_) async => const DailySummary(
          date: '2026-12-14',
          targets: null,
          consumed: MealConsumed(
            calories: 0,
            proteinG: 0,
            carbsG: 0,
            fatG: 0,
            fiberG: 0,
          ),
        ),
      );

      final fixedNow = DateTime(2026, 12, 14, 12, 0);
      final container = ProviderContainer(
        overrides: [
          mealRepositoryProvider.overrideWithValue(repo),
          nutritionClockProvider.overrideWithValue(() => fixedNow),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(
        nutritionDayControllerProvider.notifier,
      );
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      clearInteractions(repo);

      // Simulate sign-out invalidation leaving a previously captured controller.
      container.invalidate(nutritionDayControllerProvider);
      container.invalidate(selectedNutritionDateProvider);

      final meal = Meal(
        id: 'm1',
        userId: 'u1',
        name: 'Oats',
        calories: 300,
        mealType: MealType.breakfast,
        date: '2026-12-14',
        source: MealSource.manual,
        createdAt: DateTime.utc(2026, 12, 14),
        updatedAt: DateTime.utc(2026, 12, 14),
      );

      await controller.refreshForDate(fixedNow);
      await controller.refresh();
      await controller.loadDay('2026-12-14');
      await controller.selectDate(DateTime(2026, 12, 13));
      await controller.stepDay(-1);
      await controller.onTabEntered();
      await controller.syncClockIfNeeded();
      await controller.deleteMeal(meal);

      verifyZeroInteractions(repo);
    },
  );
}
