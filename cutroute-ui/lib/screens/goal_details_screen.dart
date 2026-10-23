import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/kinetic_card.dart';
import '../core/widgets/kinetic_button.dart';

class GoalDetailsScreen extends StatefulWidget {
  const GoalDetailsScreen({super.key});

  @override
  State<GoalDetailsScreen> createState() => _GoalDetailsScreenState();
}

class _GoalDetailsScreenState extends State<GoalDetailsScreen> {
  String _selectedObjective = 'Lose Fat';
  double _activityLevel = 4; // 1 to 5
  final _weightController = TextEditingController();

  final List<Map<String, dynamic>> _objectives = [
    {'title': 'Lose Fat', 'icon': Icons.local_fire_department},
    {'title': 'Lose Weight', 'icon': Icons.trending_down},
    {'title': 'Hypertrophy', 'icon': Icons.fitness_center},
    {'title': 'Maintenance', 'icon': Icons.sync_alt},
  ];

  final List<String> _activityLabels = [
    'Sedentary',
    'Lightly',
    'Moderately',
    'Very Active',
    'Athlete',
  ];

  @override
  void dispose() {
    _weightController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/app-purpose');
            }
          },
        ),
        title: Text(
          'Goal Setting',
          style: AppTypography.titleLarge.copyWith(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background effects
          Positioned(
            top: 100,
            right: -80,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primary.withValues(alpha: 0.05),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.05),
                    blurRadius: 120,
                    spreadRadius: 40,
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: 100,
            left: -80,
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.secondary.withValues(alpha: 0.05),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.secondary.withValues(alpha: 0.05),
                    blurRadius: 100,
                    spreadRadius: 30,
                  ),
                ],
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 16,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 600),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Progress
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'STEP 3 OF 4',
                                  style: AppTypography.labelSmall.copyWith(
                                    letterSpacing: 2,
                                  ),
                                ),
                                Text(
                                  '75% COMPLETE',
                                  style: AppTypography.labelSmall.copyWith(
                                    letterSpacing: 2,
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            LinearProgressIndicator(
                              value: 0.75,
                              minHeight: 6,
                              backgroundColor:
                                  AppColors.surfaceContainerHighest,
                              valueColor: const AlwaysStoppedAnimation(
                                AppColors.primary,
                              ),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            const SizedBox(height: 48),

                            RichText(
                              text: TextSpan(
                                text: 'Define your ',
                                style: AppTypography.displayLarge.copyWith(
                                  fontSize: 40,
                                  height: 1.1,
                                ),
                                children: [
                                  TextSpan(
                                    text: 'target.',
                                    style: AppTypography.displayLarge.copyWith(
                                      fontSize: 40,
                                      height: 1.1,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Precision is the foundation of high-performance. Provide your specific metrics to calibrate your personalized atelier plan.',
                              style: AppTypography.bodyLarge.copyWith(
                                color: AppColors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 48),

                            // Target Weight
                            KineticCard(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'TARGET WEIGHT',
                                        style: AppTypography.labelSmall
                                            .copyWith(
                                              letterSpacing: 1.5,
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                                      const Icon(
                                        Icons.monitor_weight_outlined,
                                        color: AppColors.primary,
                                        size: 24,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.baseline,
                                    textBaseline: TextBaseline.alphabetic,
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: _weightController,
                                          keyboardType:
                                              const TextInputType.numberWithOptions(
                                                decimal: true,
                                              ),
                                          style: AppTypography.displayLarge
                                              .copyWith(fontSize: 56),
                                          decoration: InputDecoration(
                                            border: InputBorder.none,
                                            hintText: '00.0',
                                            hintStyle: AppTypography
                                                .displayLarge
                                                .copyWith(
                                                  fontSize: 56,
                                                  color: AppColors
                                                      .surfaceContainerHighest,
                                                ),
                                          ),
                                        ),
                                      ),
                                      Text(
                                        'kg',
                                        style: AppTypography.headlineMedium
                                            .copyWith(
                                              color: AppColors.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 24),

                            // Objective Strategy
                            KineticCard(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'OBJECTIVE STRATEGY',
                                    style: AppTypography.labelSmall.copyWith(
                                      letterSpacing: 1.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                  GridView.count(
                                    crossAxisCount: 2,
                                    shrinkWrap: true,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    mainAxisSpacing: 12,
                                    crossAxisSpacing: 12,
                                    childAspectRatio: 1.5,
                                    children: _objectives.map((obj) {
                                      final isSelected =
                                          _selectedObjective == obj['title'];
                                      return GestureDetector(
                                        onTap: () => setState(
                                          () =>
                                              _selectedObjective = obj['title'],
                                        ),
                                        child: AnimatedContainer(
                                          duration: const Duration(
                                            milliseconds: 200,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isSelected
                                                ? AppColors
                                                      .surfaceContainerHighest
                                                : AppColors.surfaceContainerLow,
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            border: Border.all(
                                              color: isSelected
                                                  ? AppColors.primary
                                                  : Colors.transparent,
                                              width: 2,
                                            ),
                                          ),
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                obj['icon'],
                                                color: isSelected
                                                    ? AppColors.primary
                                                    : AppColors
                                                          .onSurfaceVariant,
                                                size: 28,
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                obj['title'],
                                                style: AppTypography.titleMedium
                                                    .copyWith(
                                                      color: isSelected
                                                          ? AppColors.onSurface
                                                          : AppColors
                                                                .onSurfaceVariant,
                                                      fontWeight: isSelected
                                                          ? FontWeight.bold
                                                          : FontWeight.normal,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 24),

                            // Activity Level
                            KineticCard(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'ACTIVITY LEVEL',
                                        style: AppTypography.labelSmall
                                            .copyWith(
                                              letterSpacing: 1.5,
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.secondaryContainer,
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                        child: Text(
                                          _activityLabels[_activityLevel
                                                      .toInt() -
                                                  1]
                                              .toUpperCase(),
                                          style: AppTypography.labelSmall
                                              .copyWith(
                                                color: AppColors.secondary,
                                                fontWeight: FontWeight.bold,
                                                letterSpacing: 1,
                                                fontSize: 10,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 24),
                                  SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      activeTrackColor: AppColors.primary,
                                      inactiveTrackColor:
                                          AppColors.surfaceContainerHighest,
                                      thumbColor: AppColors.primary,
                                      overlayColor: AppColors.primary
                                          .withValues(alpha: 0.2),
                                      trackHeight: 6,
                                    ),
                                    child: Slider(
                                      value: _activityLevel,
                                      min: 1,
                                      max: 5,
                                      divisions: 4,
                                      onChanged: (val) {
                                        setState(() {
                                          _activityLevel = val;
                                        });
                                      },
                                    ),
                                  ),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: List.generate(5, (index) {
                                      final isSelected =
                                          index + 1 == _activityLevel.toInt();
                                      return Text(
                                        _activityLabels[index],
                                        style: AppTypography.labelSmall
                                            .copyWith(
                                              fontSize: 10,
                                              color: isSelected
                                                  ? AppColors.primary
                                                  : AppColors.onSurfaceVariant,
                                              fontWeight: isSelected
                                                  ? FontWeight.bold
                                                  : FontWeight.normal,
                                            ),
                                      );
                                    }),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 24),

                            // Insight Card
                            KineticCard(
                              padding: const EdgeInsets.all(24),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(
                                        alpha: 0.1,
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(
                                      Icons.psychology,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Dynamic Calculation',
                                          style: AppTypography.titleMedium
                                              .copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Our kinetic engine uses your Basal Metabolic Rate (BMR) and activity thermogenesis to architect the optimal macronutrient split for your specific physique goal.',
                                          style: AppTypography.bodyMedium
                                              .copyWith(
                                                color:
                                                    AppColors.onSurfaceVariant,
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
                      ),
                    ),
                  ),
                ),

                // Bottom Bar
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(alpha: 0.9),
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: KineticButton(
                        text: 'Calculate Plan',
                        // icon: Icons.analytics,
                        onPressed: () {
                          // Submit step 3, go to dashboard
                          context.go('/dashboard');
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
