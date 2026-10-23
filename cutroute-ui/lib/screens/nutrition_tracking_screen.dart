import 'package:flutter/material.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/kinetic_card.dart';
import '../core/widgets/kinetic_bottom_nav.dart';
import '../core/widgets/kinetic_input.dart';
import '../core/widgets/kinetic_profile_avatar.dart';
import '../core/models/models.dart';

class NutritionTrackingScreen extends StatelessWidget {
  const NutritionTrackingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = MockData.currentUser;
    final meals = MockData.todayMeals;

    int totalCalories = meals.fold(0, (sum, meal) => sum + meal.calories);
    int caloriesRemaining = (user.dailyCalorieTarget ?? 2000) - totalCalories;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceContainerLow,
        scrolledUnderElevation: 0,
        elevation: 0,
        title: Row(
          children: [
            const KineticProfileAvatar(
              imageUrl:
                  'https://lh3.googleusercontent.com/aida-public/AB6AXuA-6_vO9nZt-Wp99b4z1Y1w0j_vX7d8E-PzZ8vL3SgY0_v8Q_Z-VzE_P-Z-vX7d8E-PzZ8vL3SgY0_v8Q_Z-VzE_P-Z-vX7d8E-PzZ8vL3SgY0_v8Q_Z-VzE_P-Z-vX7d8E-PzZ8vL3SgY0_v8Q_Z-VzE_P-Z-vX7d8E-PzZ8vL3SgY0_v8Q_Z-VzE_P-Z-vX7d8E-PzZ8vL3SgY0_v8Q_Z-VzE_P-Z-vX7d8E-PzZ8vL3SgY0_v8Q_Z-VzE_P-Z-vX7d',
              size: 32,
            ),
            const SizedBox(width: 12),
            Text(
              'Nutrition',
              style: AppTypography.displaySmall.copyWith(
                fontSize: 18,
                color: AppColors.secondary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.psychology, color: AppColors.secondary),
            onPressed: () {},
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
          bottom: 120,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildAiLookupSection(),
            const SizedBox(height: 32),
            _buildIntakeSummary(totalCalories, caloriesRemaining),
            const SizedBox(height: 48),
            _buildDailyLogs(meals),
          ],
        ),
      ),
      extendBody: true,
      bottomNavigationBar: const KineticBottomNav(currentIndex: 2),
      floatingActionButton: FloatingActionButton(
        onPressed: () {},
        backgroundColor: AppColors.secondary,
        foregroundColor: AppColors.onSecondary,
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildAiLookupSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'SMART LOGGING',
          style: AppTypography.labelSmall.copyWith(
            color: AppColors.secondary,
            letterSpacing: 2,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: KineticInput(
                controller: TextEditingController(),
                placeholder: 'Try "Bowl of oatmeal with honey"',
              ),
            ),
            const SizedBox(width: 12),
            Container(
              height: 56,
              width: 56,
              decoration: BoxDecoration(
                color: AppColors.secondary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.secondary.withValues(alpha: 0.2),
                ),
              ),
              child: const Icon(Icons.psychology, color: AppColors.secondary),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildIntakeSummary(int total, int remaining) {
    return Column(
      children: [
        KineticCard(
          padding: const EdgeInsets.all(24),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Calories Remaining',
                    style: AppTypography.labelSmall.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    remaining.toString(),
                    style: AppTypography.displaySmall.copyWith(
                      fontSize: 40,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.secondary.withValues(alpha: 0.2),
                    width: 4,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  '${((total / 2200) * 100).toInt()}%',
                  style: AppTypography.labelLarge.copyWith(
                    color: AppColors.secondary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _buildMacroCard(
                'Protein',
                '142g',
                '92%',
                AppColors.secondary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildMacroCard('Carbs', '210g', '78%', AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildMacroCard('Fats', '54g', '62%', AppColors.tertiary),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMacroCard(
    String label,
    String value,
    String percent,
    Color color,
  ) {
    return KineticCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: AppTypography.labelSmall.copyWith(
              fontSize: 8,
              letterSpacing: 1,
              color: AppColors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: AppTypography.bodyLarge.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: 0.8,
            backgroundColor: color.withValues(alpha: 0.1),
            valueColor: AlwaysStoppedAnimation<Color>(color),
            minHeight: 2,
            borderRadius: BorderRadius.circular(1),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyLogs(List<Meal> meals) {
    final types = MealType.values;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'DAILY LOGS',
          style: AppTypography.labelSmall.copyWith(
            color: AppColors.onSurfaceVariant,
            letterSpacing: 2,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 24),
        ...types.map((type) {
          final typeMeals = meals.where((m) => m.mealType == type).toList();
          return _buildMealSection(type, typeMeals);
        }),
      ],
    );
  }

  Widget _buildMealSection(MealType type, List<Meal> meals) {
    final title = type.name[0].toUpperCase() + type.name.substring(1);

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: AppTypography.titleLarge.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            if (meals.isEmpty)
              IconButton(
                onPressed: () {},
                icon: const Icon(
                  Icons.add_circle_outline,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (meals.isEmpty)
          _buildAddMealPlaceholder()
        else
          ...meals.map((m) => _buildMealCard(m)),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildMealCard(Meal meal) {
    return KineticCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.restaurant,
              color: AppColors.secondary,
              size: 20,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  meal.name,
                  style: AppTypography.bodyLarge.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${meal.proteinG}g Protein • ${meal.carbsG}g Carbs',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '${meal.calories}',
            style: AppTypography.bodyLarge.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.secondary,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            'kcal',
            style: AppTypography.labelSmall.copyWith(
              color: AppColors.onSurfaceVariant,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddMealPlaceholder() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.2),
          style: BorderStyle.solid,
        ),
      ),
      child: Column(
        children: [
          Icon(
            Icons.add_circle_outline,
            color: AppColors.onSurfaceVariant.withValues(alpha: 0.4),
            size: 24,
          ),
          const SizedBox(height: 8),
          Text(
            'Add Meal',
            style: AppTypography.labelSmall.copyWith(
              color: AppColors.onSurfaceVariant.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }
}
