import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/kinetic_card.dart';

class AppPurposeScreen extends StatelessWidget {
  const AppPurposeScreen({super.key});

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
              context.go('/onboarding');
            }
          },
        ),
        title: Text(
          'CutRoute',
          style: AppTypography.titleLarge.copyWith(
            fontWeight: FontWeight.w900,
            color: AppColors.primary,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 32.0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Progress Indicator
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'STEP 2 OF 4',
                              style: AppTypography.labelSmall.copyWith(
                                letterSpacing: 2,
                              ),
                            ),
                            Text(
                              '50% COMPLETE',
                              style: AppTypography.labelSmall.copyWith(
                                letterSpacing: 2,
                                color: AppColors.primary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: 0.5,
                          minHeight: 4,
                          backgroundColor: AppColors.surfaceContainerHighest,
                          valueColor: const AlwaysStoppedAnimation(
                            AppColors.primary,
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 64),

                  // Main Content
                  Text(
                    'What is your\nprimary focus?',
                    textAlign: TextAlign.center,
                    style: AppTypography.displayLarge.copyWith(
                      fontSize: 40,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Choose the path that best aligns with your current fitness journey. You can always change this later.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyLarge.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 48),

                  // Choices Grid
                  LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth > 600) {
                        return Row(
                          children: [
                            Expanded(child: _buildChoiceCard(context, 1)),
                            const SizedBox(width: 24),
                            Expanded(child: _buildChoiceCard(context, 2)),
                          ],
                        );
                      } else {
                        return Column(
                          children: [
                            _buildChoiceCard(context, 1),
                            const SizedBox(height: 16),
                            _buildChoiceCard(context, 2),
                          ],
                        );
                      }
                    },
                  ),

                  const SizedBox(height: 48),

                  TextButton.icon(
                    onPressed: () {},
                    icon: const Icon(
                      Icons.help_outline,
                      size: 20,
                      color: AppColors.onSurfaceVariant,
                    ),
                    label: Text(
                      'How do calculations work?',
                      style: AppTypography.bodyMedium,
                    ),
                  ),

                  const SizedBox(height: 64),

                  // Footer
                  Text(
                    'POWERED BY OBSIDIAN ENGINE V2.4',
                    style: AppTypography.labelSmall.copyWith(
                      fontSize: 10,
                      letterSpacing: 2,
                      color: AppColors.onSurfaceVariant.withValues(alpha: 0.4),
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

  Widget _buildChoiceCard(BuildContext context, int option) {
    final isOption1 = option == 1;
    final title = isOption1 ? 'Tracking Only' : 'Working Towards a Goal';
    final description = isOption1
        ? 'Log workouts and meals without a set goal. Perfect for maintaining awareness and building consistent habits.'
        : 'Get personalized targets and deficit calculations. Ideal for weight loss, muscle gain, or performance milestones.';
    final icon = isOption1 ? Icons.insights : Icons.track_changes;
    final iconColor = isOption1 ? AppColors.primary : Colors.white;
    final iconBgColor = isOption1
        ? AppColors.surfaceContainerHighest
        : AppColors.primaryContainer;

    return KineticCard(
      isInteractive: true,
      onTap: () {
        if (isOption1) {
          // If tracking only, skip to dashboard
          context.go('/dashboard');
        } else {
          // If goal, go to goal details
          context.go('/goal-details');
        }
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (!isOption1)
            Positioned(
              top: -80,
              right: -80,
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primary.withValues(alpha: 0.15),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.15),
                      blurRadius: 60,
                      spreadRadius: 20,
                    ),
                  ],
                ),
              ),
            ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: !isOption1
                      ? [
                          BoxShadow(
                            color: AppColors.primaryContainer.withValues(
                              alpha: 0.4,
                            ),
                            blurRadius: 15,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : [],
                ),
                child: Icon(icon, color: iconColor, size: 32),
              ),
              const SizedBox(height: 24),
              Text(
                title,
                style: AppTypography.titleLarge.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(description, style: AppTypography.bodyMedium),
              const SizedBox(height: 24),
              Row(
                children: [
                  Text(
                    'Select this path',
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.arrow_forward,
                    size: 16,
                    color: AppColors.primary,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
