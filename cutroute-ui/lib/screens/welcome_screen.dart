import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/kinetic_button.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Get screen width to handle responsiveness
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth > 900;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background atmospheric element (simulated image from HTML overlay)
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: screenWidth * (isDesktop ? 0.33 : 0.6),
            child: Opacity(
              opacity: 0.15,
              child: Image.network(
                'https://lh3.googleusercontent.com/aida-public/AB6AXuDDRKEtaJmq_Z5upO9S6XwmoENXHj0cE9TnZBkNZf4URV-YhMrX30ZcWKgkcfwteo2lQ2p-_LLTEAO41XKyBTp2YLHXNSFRZ5bnU8HgkE19lzuKXhItRGtcW4rdNjsKX98k8uAA8t_Xh5nL4PUmrgoASGaCT2pZxBx-TVGDD2HBH6-YXCQjOeQLQBLZpWAHdgEQKRf6kL1--ePffHJ9f8k4M6eA2mQHBbNmvanFyFvqApaZ5tvh-HmRlyioSRY0yigozlglzuVKjFE',
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => const SizedBox(),
              ),
            ),
          ),
          // Gradient fading out the image
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.surface,
                    AppColors.surface.withValues(alpha: 0.4),
                  ],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: const [0.5, 1.0],
                ),
              ),
            ),
          ),

          SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: isDesktop ? 64.0 : 24.0,
                vertical: 32.0,
              ),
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
                            colors: [
                              AppColors.primary,
                              AppColors.primaryContainer,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        child: const Icon(
                          Icons.route_outlined,
                          color: Colors.white,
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

                  SizedBox(height: isDesktop ? 120 : 64),

                  // Hero Content
                  Wrap(
                    spacing: 48,
                    runSpacing: 48,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // Text Section
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 500),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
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
                                fontSize: isDesktop ? 72 : 48,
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
                                  fontSize: isDesktop ? 72 : 48,
                                  color:
                                      Colors.white, // Required for ShaderMask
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
                            const SizedBox(height: 40),
                            // Actions
                            Wrap(
                              spacing: 16,
                              runSpacing: 16,
                              children: [
                                SizedBox(
                                  width: 200,
                                  child: KineticButton(
                                    text: 'Get Started',
                                    onPressed: () => context.go('/signup'),
                                  ),
                                ),
                                Container(
                                  width: 140,
                                  height: 56,
                                  alignment: Alignment.center,
                                  child: TextButton(
                                    onPressed: () {},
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
                          ],
                        ),
                      ),

                      // Kinetic Widgets preview hidden on smaller mobile, visible on tablet+
                      if (screenWidth > 768)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 350),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: AppColors.primary.withValues(
                                      alpha: 0.1,
                                    ),
                                    width: 1,
                                  ),
                                ),
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Icon(
                                          Icons.analytics,
                                          color: AppColors.primary,
                                        ),
                                        Text(
                                          'Live Metrics',
                                          style: AppTypography.labelSmall,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 32),
                                    LinearProgressIndicator(
                                      value: 0.85,
                                      minHeight: 8,
                                      backgroundColor:
                                          AppColors.surfaceContainerHighest,
                                      valueColor: const AlwaysStoppedAnimation(
                                        AppColors.primary,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          '2,840',
                                          style: AppTypography.headlineMedium,
                                        ),
                                        Text(
                                          'kcal / 3,200',
                                          style: AppTypography.bodyMedium,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
