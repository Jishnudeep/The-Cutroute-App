import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../theme/colors.dart';
import '../theme/typography.dart';

class KineticBottomNav extends StatelessWidget {
  final int currentIndex;

  const KineticBottomNav({super.key, required this.currentIndex});

  void _onTap(BuildContext context, int index) {
    if (index == currentIndex) return;

    switch (index) {
      case 0:
        context.go('/dashboard');
        break;
      case 1:
        context.go('/workouts');
        break;
      case 2:
        context.go('/nutrition');
        break;
      case 3:
        context.go('/cardio');
        break;
      case 4:
        context.go('/ai-reviews');
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh.withValues(alpha: 0.8),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 40,
            offset: const Offset(0, -10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: BottomNavigationBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            type: BottomNavigationBarType.fixed,
            showSelectedLabels: true,
            showUnselectedLabels: true,
            selectedItemColor: AppColors.onSurface,
            unselectedItemColor: AppColors.onSurfaceVariant.withValues(
              alpha: 0.6,
            ),
            selectedLabelStyle: AppTypography.labelLarge.copyWith(
              fontSize: 10,
              letterSpacing: 0.5,
            ),
            unselectedLabelStyle: AppTypography.labelLarge.copyWith(
              fontSize: 10,
              letterSpacing: 0.5,
            ),
            currentIndex: currentIndex,
            onTap: (index) => _onTap(context, index),
            items: [
              _buildNavItem(Icons.dashboard, 'Dashboard', 0),
              _buildNavItem(Icons.fitness_center, 'Workouts', 1),
              _buildNavItem(Icons.restaurant, 'Nutrition', 2),
              _buildNavItem(Icons.speed, 'Cardio', 3),
              _buildNavItem(Icons.psychology, 'AI Reviews', 4),
            ],
          ),
        ),
      ),
    );
  }

  BottomNavigationBarItem _buildNavItem(
    IconData icon,
    String label,
    int index,
  ) {
    final isSelected = currentIndex == index;
    return BottomNavigationBarItem(
      icon: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primaryContainer.withValues(alpha: 0.1)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: isSelected ? AppColors.primary : null),
      ),
      label: label,
    );
  }
}
