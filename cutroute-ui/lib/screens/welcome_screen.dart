import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/kinetic_button.dart';
import '../features/auth/auth_controller.dart';

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 32.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Branding Header
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      gradient: const LinearGradient(
                        colors: [AppColors.primary, AppColors.primaryContainer],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: const Icon(
                      Icons.route_outlined,
                      color: AppColors.onGradient,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'CutRoute',
                    style: AppTypography.titleLarge.copyWith(
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 64),

              // Hero Tag
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  'ELITE PERFORMANCE',
                  style: AppTypography.labelSmall.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2.0,
                  ),
                ),
              ),

              const SizedBox(height: 16),

              Text(
                'Your journey,\n',
                style: AppTypography.displayLarge.copyWith(
                  fontSize: 48,
                  height: 0.9,
                ),
              ),

              ShaderMask(
                shaderCallback: (bounds) => const LinearGradient(
                  colors: [
                    AppColors.primary,
                    AppColors.primaryContainer,
                    AppColors.secondary,
                  ],
                ).createShader(bounds),
                child: Text(
                  'optimized.',
                  style: AppTypography.displayLarge.copyWith(
                    fontSize: 48,
                    color: Colors.white,
                    height: 0.9,
                  ),
                ),
              ),

              const SizedBox(height: 24),

              Text(
                'The precision workout and nutrition tracker for elite performance. Harness data-driven insights to break your plateaus.',
                style: AppTypography.bodyLarge.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),

              const SizedBox(height: 48),

              // Actions
              KineticButton(
                text: 'Get Started',
                onPressed: () {
                  ref
                      .read(authControllerProvider.notifier)
                      .clearSessionExpiredMessage();
                  context.go('/signup');
                },
              ),

              const SizedBox(height: 16),

              Center(
                child: TextButton(
                  onPressed: () {
                    ref
                        .read(authControllerProvider.notifier)
                        .clearSessionExpiredMessage();
                    context.go('/signin');
                  },
                  child: Text(
                    'Sign In',
                    style: AppTypography.titleMedium.copyWith(
                      color: AppColors.onSurface,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
