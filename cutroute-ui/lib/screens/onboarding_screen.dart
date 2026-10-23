import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/kinetic_button.dart';
import '../core/widgets/kinetic_input.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  String _selectedGender = 'Male';
  final _ageController = TextEditingController();
  final _heightController = TextEditingController();

  // Weight Slider State
  double _currentWeight = 78.5;
  late ScrollController _weightScrollController;
  final double _minWeight = 30.0;
  final double _maxWeight = 150.0;
  final double _itemWidth = 20.0; // Width of each ruler line unit

  @override
  void initState() {
    super.initState();
    // Initial offset to represent 78.5kg
    // 0.1kg per itemWidth? No, let's say 1 unit = 0.5kg
    // or 1 unit = 1kg.
    // Let's go with 0.1kg per unit (itemWidth) for high precision.
    double initialOffset = (_currentWeight - _minWeight) * 10 * _itemWidth;
    _weightScrollController = ScrollController(
      initialScrollOffset: initialOffset,
    );
    _weightScrollController.addListener(_onWeightScroll);
  }

  void _onWeightScroll() {
    double offset = _weightScrollController.offset;
    double weight = _minWeight + (offset / (_itemWidth * 10));
    if (weight < _minWeight) weight = _minWeight;
    if (weight > _maxWeight) weight = _maxWeight;

    if ((weight - _currentWeight).abs() > 0.01) {
      setState(() {
        _currentWeight = weight;
      });
    }
  }

  @override
  void dispose() {
    _ageController.dispose();
    _heightController.dispose();
    _weightScrollController.removeListener(_onWeightScroll);
    _weightScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Step Indicator
                  Row(
                    children: [
                      Expanded(child: _buildStepIndicator(true)),
                      const SizedBox(width: 8),
                      Expanded(child: _buildStepIndicator(false)),
                      const SizedBox(width: 8),
                      Expanded(child: _buildStepIndicator(false)),
                      const SizedBox(width: 16),
                      Text(
                        'STEP 1 OF 3',
                        style: AppTypography.labelSmall.copyWith(
                          letterSpacing: 2,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 40),

                  Text(
                    'Let\'s personalize\nyour plan',
                    style: AppTypography.displayLarge.copyWith(
                      fontSize: 40,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'We use these metrics to calculate your basal metabolic rate and optimize your workout intensity.',
                    style: AppTypography.bodyLarge.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 48),

                  // Gender Segmented Control
                  Text(
                    'GENDER',
                    style: AppTypography.labelSmall.copyWith(
                      letterSpacing: 1.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppColors.outlineVariant.withValues(alpha: 0.1),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(child: _buildGenderButton('Male', Icons.male)),
                        Expanded(
                          child: _buildGenderButton('Female', Icons.female),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Age & Height Row
                  Row(
                    children: [
                      Expanded(
                        child: KineticInput(
                          label: 'AGE (Yrs)',
                          hintText: '24',
                          controller: _ageController,
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: KineticInput(
                          label: 'HEIGHT (cm)',
                          hintText: '180',
                          controller: _heightController,
                          keyboardType: TextInputType.number,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),

                  // Weight interactive slider
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'WEIGHT',
                        style: AppTypography.labelSmall.copyWith(
                          letterSpacing: 1.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            _currentWeight.toStringAsFixed(1),
                            style: AppTypography.displayLarge.copyWith(
                              fontSize: 32,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text('kg', style: AppTypography.bodyMedium),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    height: 80,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppColors.outlineVariant.withValues(alpha: 0.1),
                      ),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return Stack(
                          alignment: Alignment.center,
                          children: [
                            // Scrollable Ruler
                            ListView.builder(
                              controller: _weightScrollController,
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              // Add padding to center the initial/final values based on container width
                              padding: EdgeInsets.symmetric(
                                horizontal:
                                    constraints.maxWidth / 2 - (_itemWidth / 2),
                              ),
                              itemCount:
                                  ((_maxWeight - _minWeight) * 10).toInt() + 1,
                              itemBuilder: (context, index) {
                                final bool isMajor = index % 10 == 0;
                                final bool isHalf = index % 5 == 0 && !isMajor;

                                return Container(
                                  width: _itemWidth,
                                  alignment: Alignment.center,
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Container(
                                        width: isMajor ? 2 : 1,
                                        height: isMajor
                                            ? 32
                                            : (isHalf ? 24 : 16),
                                        color: AppColors.onSurfaceVariant
                                            .withValues(
                                              alpha: isMajor ? 0.6 : 0.3,
                                            ),
                                      ),
                                      if (isMajor) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          '${(_minWeight + index / 10).toInt()}',
                                          style: AppTypography.labelSmall
                                              .copyWith(
                                                fontSize: 8,
                                                color:
                                                    AppColors.onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              },
                            ),
                            // Center marker (static)
                            IgnorePointer(
                              child: Container(
                                width: 3,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(2),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.primary.withValues(
                                        alpha: 0.6,
                                      ),
                                      blurRadius: 15,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 64),
                  KineticButton(
                    text: 'Next Step',
                    onPressed: () {
                      context.go('/app-purpose');
                    },
                  ),
                  const SizedBox(height: 24),
                  Center(
                    child: Text(
                      'YOU CAN ALWAYS UPDATE THIS DATA LATER IN PROFILE SETTINGS',
                      style: AppTypography.labelSmall.copyWith(
                        fontSize: 10,
                        color: AppColors.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepIndicator(bool isActive) {
    return Container(
      height: 6,
      decoration: BoxDecoration(
        color: isActive ? AppColors.primary : AppColors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(3),
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.4),
                  blurRadius: 10,
                ),
              ]
            : null,
      ),
    );
  }

  Widget _buildGenderButton(String text, IconData icon) {
    bool isSelected = _selectedGender == text;
    return GestureDetector(
      onTap: () => setState(() => _selectedGender = text),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.surfaceContainerHigh
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 20,
              color: isSelected
                  ? AppColors.primary
                  : AppColors.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Text(
              text,
              style: AppTypography.titleMedium.copyWith(
                color: isSelected
                    ? AppColors.primary
                    : AppColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
