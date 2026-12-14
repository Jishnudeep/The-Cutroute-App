import 'package:flutter/material.dart';
import '../../core/theme/colors.dart';
import '../../core/theme/typography.dart';
import '../../core/utils/date_formatting.dart';
import '../../core/widgets/kinetic_card.dart';
import 'profile_models.dart';

/// Shows the saved daily calorie and macro targets, maintenance calories,
/// floor note when applied, and the non-medical disclaimer.
/// Shared by "Your daily targets" and Profile's "Daily targets" card.
class DailyTargetsSummaryBody extends StatelessWidget {
  final Profile profile;

  const DailyTargetsSummaryBody({super.key, required this.profile});

  @override
  Widget build(BuildContext context) {
    final calories = profile.dailyCalorieTarget;
    if (calories == null) {
      return const SizedBox.shrink();
    }
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final stackMacros = textScale > 1.35;

    final macroTiles = [
      _MacroTargetTile(
        label: 'Protein',
        grams: profile.dailyProteinTargetG,
        accent: AppColors.secondary,
      ),
      _MacroTargetTile(
        label: 'Carbs',
        grams: profile.dailyCarbsTargetG,
        accent: AppColors.primary,
      ),
      _MacroTargetTile(
        label: 'Fat',
        grams: profile.dailyFatTargetG,
        accent: AppColors.tertiary,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${formatCommaInt(calories)} kcal',
                style: AppTypography.metric.copyWith(
                  color: AppColors.secondary,
                ),
              ),
              Text(
                'per day',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (stackMacros)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < macroTiles.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                macroTiles[i],
              ],
            ],
          )
        else
          Row(
            children: [
              for (var i = 0; i < macroTiles.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: macroTiles[i]),
              ],
            ],
          ),
        if (profile.maintenanceCalories != null) ...[
          const SizedBox(height: 16),
          Text(
            'Calories to stay at your weight: '
            '${formatCommaInt(profile.maintenanceCalories!)}',
            style: AppTypography.bodyMedium.copyWith(
              color: AppColors.onSurface,
            ),
          ),
        ],
        if (profile.floorApplied == true) ...[
          const SizedBox(height: 8),
          Text(
            'We kept this at ${formatCommaInt(calories)} kcal, the lowest we suggest.',
            style: AppTypography.bodyMedium.copyWith(color: AppColors.primary),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          'These are estimates, not medical advice.',
          style: AppTypography.bodySmall.copyWith(
            color: AppColors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class DailyTargetsCard extends StatelessWidget {
  final Profile profile;

  const DailyTargetsCard({super.key, required this.profile});

  @override
  Widget build(BuildContext context) {
    return KineticCard(
      padding: const EdgeInsets.all(20),
      child: DailyTargetsSummaryBody(profile: profile),
    );
  }
}

class _MacroTargetTile extends StatelessWidget {
  final String label;
  final int? grams;
  final Color accent;

  const _MacroTargetTile({
    required this.label,
    required this.grams,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: AppTypography.labelSmall.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              grams == null ? '-' : '${formatCommaInt(grams!)} g',
              style: AppTypography.titleMedium.copyWith(
                color: accent,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
