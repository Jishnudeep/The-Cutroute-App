import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/kinetic_bottom_nav.dart';
import '../core/widgets/kinetic_button.dart';

/// A plain placeholder for tabs that are not built yet. It never shows
/// numbers or sample content.
class ComingSoonScreen extends StatelessWidget {
  final String title;
  final String message;
  final IconData icon;

  /// Which bottom bar tab to highlight.
  final int navIndex;

  const ComingSoonScreen({
    super.key,
    required this.title,
    required this.message,
    required this.icon,
    required this.navIndex,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceContainerLow,
        scrolledUnderElevation: 0,
        elevation: 0,
        title: Text(
          title,
          style: AppTypography.displaySmall.copyWith(
            fontSize: 18,
            color: AppColors.primary,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(
            left: 24,
            right: 24,
            top: 24,
            bottom: 120,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ExcludeSemantics(
                  child: Icon(icon, size: 64, color: AppColors.primary),
                ),
                const SizedBox(height: 24),
                Text(
                  'Coming soon',
                  textAlign: TextAlign.center,
                  style: AppTypography.headlineMedium,
                ),
                const SizedBox(height: 12),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyLarge.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 32),
                KineticButton(
                  text: 'Go to Workouts',
                  onPressed: () => context.go('/workouts'),
                ),
              ],
            ),
          ),
        ),
      ),
      extendBody: true,
      bottomNavigationBar: KineticBottomNav(currentIndex: navIndex),
    );
  }
}
