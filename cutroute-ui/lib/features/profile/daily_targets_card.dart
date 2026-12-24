import 'package:flutter/material.dart';
import '../../core/theme/orange_theme.dart';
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
      _MacroTargetTile(label: 'Protein', grams: profile.dailyProteinTargetG),
      _MacroTargetTile(label: 'Carbs', grams: profile.dailyCarbsTargetG),
      _MacroTargetTile(label: 'Fat', grams: profile.dailyFatTargetG),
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
                style: OrangeTypography.screenTitle.copyWith(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text('per day', style: OrangeTypography.bodyMuted),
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
            style: OrangeTypography.bodyMuted.copyWith(
              color: OrangeColors.text,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
        if (profile.floorApplied == true) ...[
          const SizedBox(height: 8),
          Text(
            'We kept this at ${formatCommaInt(calories)} kcal, the lowest we suggest.',
            style: OrangeTypography.bodyMuted.copyWith(
              color: OrangeColors.text,
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          'These are estimates, not medical advice.',
          style: OrangeTypography.cardSubtitle,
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

  const _MacroTargetTile({required this.label, required this.grams});

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: OrangeColors.raised,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: OrangeTypography.cardSubtitle),
            const SizedBox(height: 4),
            Text(
              grams == null ? '-' : '${formatCommaInt(grams!)} g',
              style: OrangeTypography.rowValue,
            ),
          ],
        ),
      ),
    );
  }
}
