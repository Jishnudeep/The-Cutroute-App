import 'package:flutter/material.dart';

import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_card.dart';
import '../core/widgets/kinetic_bottom_nav.dart';
import '../core/widgets/kinetic_profile_avatar.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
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
                  'https://lh3.googleusercontent.com/aida-public/AB6AXuB85ms0rsn4EAZr2juBxhaLHWAdn8qN2vz6Ja27SmmxhIl06QsCv_pk1vAMMoEX0ZEmJLcEmnm6gzJCYV8Rq3gJxavcnIBu65MOQu0en1AzLFENJ1A9tbABnvA0r_I_9cB8tze4VW1b9csxmDCM3L_XJI3hy6B40SreGUIm4PeZPiyAKZMdTQ6ibK0jPCyg4WlYIRa9I0q6NBnic27nDB7q3toxe9hI2JNk9bjHvzhuZezhwDJnQ1jIEHiwQ-24TDitq035TJGhONg',
              size: 40,
              borderWidth: 2,
            ),
            const SizedBox(width: 12),
            Text(
              'Dashboard',
              style: AppTypography.displaySmall.copyWith(
                fontSize: 18,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    'CutRoute',
                    style: AppTypography.displayLarge.copyWith(fontSize: 18),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  icon: const Icon(
                    Icons.settings,
                    color: AppColors.primary,
                    size: 20,
                  ),
                  onPressed: () {},
                ),
              ],
            ),
          ),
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
          children: [
            _buildHeroWeightCard(context),
            const SizedBox(height: 24),
            _buildAiInsightsCard(),
            const SizedBox(height: 24),
            _buildNutritionCard(),
            const SizedBox(height: 24),
            _buildStrengthCard(),
            const SizedBox(height: 24),
            _buildCardioCard(),
          ],
        ),
      ),
      // Custom floating bottom nav
      extendBody: true,
      bottomNavigationBar: const KineticBottomNav(currentIndex: 0),
    );
  }

  Widget _buildHeroWeightCard(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Subtle glow effect using a positioned gradient container
          Positioned(
            right: -48,
            top: -48,
            child: Container(
              width: 192,
              height: 192,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.primary.withValues(alpha: 0.1),
                    AppColors.primary.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth > 400;

                final info = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CURRENT WEIGHT',
                      style: AppTypography.labelLarge.copyWith(
                        fontSize: 12,
                        color: AppColors.onSurfaceVariant,
                        letterSpacing: 2.0,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            '78.5',
                            style: AppTypography.displayLarge.copyWith(
                              fontSize: 48,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'kg',
                            style: AppTypography.displayMedium.copyWith(
                              fontSize: 20,
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.trending_down,
                          size: 16,
                          color: AppColors.secondary,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '-1.2 kg from last week',
                            style: AppTypography.bodyMedium.copyWith(
                              fontSize: 14,
                              color: AppColors.secondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
                final button = KineticButton(
                  text: 'Update Weight',
                  onPressed: () {},
                );

                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: info),
                      const SizedBox(width: 24),
                      // KineticButton is full-width, so it needs a bounded width in a Row.
                      SizedBox(width: 200, child: button),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [info, const SizedBox(height: 24), button],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAiInsightsCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.psychology, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              Text(
                'AI Insights',
                style: AppTypography.displaySmall.copyWith(
                  fontSize: 14,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '"Great consistency! You\'re on track for your weekly goal. Your recovery score is high—consider pushing for a PR in today\'s workout."',
            style: AppTypography.bodyLarge.copyWith(
              fontSize: 14,
              fontStyle: FontStyle.italic,
              color: AppColors.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(2),
                  ),
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: 0.88,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(2),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.5),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  '88% daily score'.toUpperCase(),
                  style: AppTypography.labelLarge.copyWith(
                    fontSize: 10,
                    color: AppColors.primary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNutritionCard() {
    return KineticCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'NUTRITION',
                    style: AppTypography.labelLarge.copyWith(
                      fontSize: 12,
                      color: AppColors.onSurfaceVariant,
                      letterSpacing: 2.0,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Fueling Progress',
                    style: AppTypography.displaySmall.copyWith(
                      fontSize: 20,
                      color: AppColors.secondary,
                    ),
                  ),
                ],
              ),
              const Icon(Icons.restaurant, color: AppColors.secondary),
            ],
          ),
          const SizedBox(height: 24),
          LayoutBuilder(
            builder: (context, constraints) {
              final useVerticalLayout = constraints.maxWidth < 280;

              if (useVerticalLayout) {
                return Column(
                  children: [
                    Center(child: _buildCircularProgress(size: 140)),
                    const SizedBox(height: 24),
                    _buildMacroBar(
                      'Protein',
                      '145g / 180g',
                      0.8,
                      AppColors.secondary,
                    ),
                    const SizedBox(height: 12),
                    _buildMacroBar(
                      'Carbs',
                      '210g / 250g',
                      0.84,
                      AppColors.primary,
                    ),
                    const SizedBox(height: 12),
                    _buildMacroBar(
                      'Fats',
                      '55g / 70g',
                      0.78,
                      AppColors.tertiary,
                    ),
                  ],
                );
              }

              return Row(
                children: [
                  _buildCircularProgress(size: 100),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      children: [
                        _buildMacroBar(
                          'Protein',
                          '145 / 180g',
                          0.8,
                          AppColors.secondary,
                        ),
                        const SizedBox(height: 14),
                        _buildMacroBar(
                          'Carbs',
                          '210 / 250g',
                          0.84,
                          AppColors.primary,
                        ),
                        const SizedBox(height: 14),
                        _buildMacroBar(
                          'Fats',
                          '55 / 70g',
                          0.78,
                          AppColors.tertiary,
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCircularProgress({double size = 120}) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CircularProgressIndicator(
            value: 1.0,
            strokeWidth: size * 0.06,
            color: AppColors.surfaceContainerHighest,
          ),
          CircularProgressIndicator(
            value: 1850 / 2200,
            strokeWidth: size * 0.06,
            strokeCap: StrokeCap.round,
            color: AppColors.secondary,
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '1,850',
                style: AppTypography.displayMedium.copyWith(
                  fontSize: size * 0.2,
                ),
              ),
              Text(
                '/ 2,200 KCAL',
                style: AppTypography.labelSmall.copyWith(
                  fontSize: size * 0.08,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMacroBar(
    String title,
    String value,
    double progress,
    Color color,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text(
              title.toUpperCase(),
              style: AppTypography.labelLarge.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
            const Spacer(),
            Text(
              value,
              style: AppTypography.labelLarge.copyWith(
                fontSize: 11,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          height: 8,
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(4),
          ),
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: progress,
            child: Container(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(4),
                boxShadow: [
                  BoxShadow(color: color.withValues(alpha: 0.2), blurRadius: 4),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStrengthCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.1),
        ),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'STRENGTH TRAINING',
                      style: AppTypography.labelLarge.copyWith(
                        fontSize: 12,
                        color: AppColors.onSurfaceVariant,
                        letterSpacing: 2.0,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Volume per Muscle',
                      style: AppTypography.displaySmall.copyWith(
                        fontSize: 18,
                        color: AppColors.primary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'TOTAL VOLUME',
                      style: AppTypography.labelLarge.copyWith(
                        fontSize: 10,
                        color: AppColors.onSurfaceVariant,
                        letterSpacing: 1.5,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            '12.8k',
                            style: AppTypography.displaySmall.copyWith(
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'kg',
                            style: AppTypography.bodyMedium.copyWith(
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 32),
          SizedBox(
            height: 160,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildStrengthBar('CHEST', 0.6),
                _buildStrengthBar('BACK', 0.85),
                _buildStrengthBar('LEGS', 0.45),
                _buildStrengthBar('ARMS', 0.3),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStrengthBar(String label, double fillPct) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: AppColors.surfaceContainer,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
                ),
                alignment: Alignment.bottomCenter,
                child: FractionallySizedBox(
                  heightFactor: fillPct,
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(8),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.3),
                          blurRadius: 15,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              label,
              style: AppTypography.labelLarge.copyWith(
                fontSize: 10,
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCardioCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.1),
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'WEEKLY CARDIO',
                style: AppTypography.labelLarge.copyWith(
                  fontSize: 12,
                  color: AppColors.onSurfaceVariant,
                  letterSpacing: 2.0,
                ),
              ),
              const Icon(Icons.speed, color: AppColors.tertiary),
            ],
          ),
          const SizedBox(height: 16),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                Text(
                  '8,420',
                  style: AppTypography.displayLarge.copyWith(fontSize: 36),
                ),
                const SizedBox(width: 8),
                Text(
                  'steps/avg',
                  style: AppTypography.bodyMedium.copyWith(
                    fontSize: 14,
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.trending_up,
                size: 16,
                color: AppColors.tertiary,
              ),
              const SizedBox(width: 4),
              Text(
                '+12% vs last week',
                style: AppTypography.labelLarge.copyWith(
                  fontSize: 12,
                  color: AppColors.tertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 32),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.tertiary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.favorite,
                    color: AppColors.tertiary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AVG. HEART RATE',
                      style: AppTypography.labelLarge.copyWith(
                        fontSize: 10,
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '64',
                          style: AppTypography.displaySmall.copyWith(
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'BPM',
                          style: AppTypography.bodyMedium.copyWith(
                            fontSize: 10,
                            color: AppColors.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
