import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/kinetic_card.dart';
import '../core/widgets/kinetic_bottom_nav.dart';
import '../core/widgets/kinetic_profile_avatar.dart';
import '../features/routines/routine_models.dart';

class WorkoutsRoutinesScreen extends StatelessWidget {
  const WorkoutsRoutinesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final routines = const <Routine>[];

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
                  'https://lh3.googleusercontent.com/aida-public/AB6AXuAzt3VOrq7dd0iH3W7SsewN3YXTeXbTSsrKRDtxFROOoZA_n7Myr5Ch7qlMgF5NNMcWuMl7kf97tUd14BSy7vV-FDjh5l7WRDZT1J_P_RPYwQRBbU_3Yv1OOKuZ9k7u3WvwnXatUZc5O3uT8CDrPnk7rFajRmL57xb4Ac_Zx6_QI7qDf7BMyT5jrd6OsxgcdlGYtaFzpejzXwLYyzHcIruBapZsGebEbD4MFC9mL6o8uWP64K0xgW7qAldw6dnUYVWISGhODvMZfs8',
              size: 32,
            ),
            const SizedBox(width: 12),
            Text(
              'Workouts',
              style: AppTypography.displaySmall.copyWith(
                fontSize: 18,
                color: AppColors.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings, color: AppColors.primary),
            onPressed: () {},
          ),
          const SizedBox(width: 8),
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader('Training History', trailing: 'May 2024'),
            const SizedBox(height: 16),
            _buildCalendarStrip(),
            const SizedBox(height: 16),
            _buildMuscleRecoveryShortcut(context),
            const SizedBox(height: 48),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'My Routines',
                  style: AppTypography.displaySmall.copyWith(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                TextButton.icon(
                  onPressed: () {},
                  icon: const Icon(
                    Icons.add_circle,
                    size: 20,
                    color: AppColors.primary,
                  ),
                  label: Text(
                    'Add',
                    style: AppTypography.labelLarge.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            if (routines.isEmpty)
              _buildEmptyState()
            else
              ...routines.map((r) => _buildRoutineCard(r, context)),
            const SizedBox(height: 48),
            _buildStatsGrid(),
          ],
        ),
      ),
      extendBody: true,
      bottomNavigationBar: const KineticBottomNav(currentIndex: 1),
    );
  }

  Widget _buildSectionHeader(String title, {String? trailing}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title.toUpperCase(),
          style: AppTypography.labelSmall.copyWith(
            color: AppColors.onSurfaceVariant,
            letterSpacing: 2,
            fontWeight: FontWeight.bold,
          ),
        ),
        if (trailing != null)
          Text(
            trailing,
            style: AppTypography.labelSmall.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
      ],
    );
  }

  Widget _buildCalendarStrip() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildCalendarDay('Mon', 12),
          _buildCalendarDay('Tue', 13, isActive: true, hasSession: true),
          _buildCalendarDay('Wed', 14),
          _buildCalendarDay('Thu', 15, isActive: true, hasSession: true),
          _buildCalendarDay('Fri', 16),
          _buildCalendarDay('Sat', 17),
          _buildCalendarDay('Sun', 18),
        ],
      ),
    );
  }

  Widget _buildCalendarDay(
    String day,
    int date, {
    bool isActive = false,
    bool hasSession = false,
  }) {
    return GestureDetector(
      onTap: () {},
      behavior: HitTestBehavior.opaque,
      child: Semantics(
        button: true,
        label: 'Select date $day $date',
        selected: isActive,
        child: SizedBox(
          width: 48,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                day.toUpperCase(),
                style: AppTypography.labelSmall.copyWith(
                  fontSize: 10,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isActive
                      ? AppColors.primary.withValues(alpha: 0.15)
                      : Colors.transparent,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Text(
                      date.toString(),
                      style: AppTypography.bodyMedium.copyWith(
                        fontWeight: isActive
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: isActive
                            ? AppColors.primary
                            : AppColors.onSurface,
                      ),
                    ),
                    if (hasSession)
                      Positioned(
                        bottom: 4,
                        child: Container(
                          width: 4,
                          height: 4,
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return KineticCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 32),
        child: Column(
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerHighest,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.fitness_center,
                    color: AppColors.onSurfaceVariant,
                    size: 32,
                  ),
                ),
                Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.outlineVariant.withValues(alpha: 0.1),
                    ),
                  ),
                ),
                Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.outlineVariant.withValues(alpha: 0.05),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              'No routines yet. Build your first program to start tracking.',
              textAlign: TextAlign.center,
              style: AppTypography.bodyLarge.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () {},
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryContainer,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 56),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 0,
              ),
              child: Text(
                'Add New Routine',
                style: AppTypography.displaySmall.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoutineCard(Routine routine, BuildContext context) {
    return KineticCard(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      isInteractive: true,
      onTap: () => context.push('/active-workout'),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.fitness_center, color: AppColors.primary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  routine.name,
                  style: AppTypography.titleLarge.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${routine.exercises.length} Exercises',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.onSurfaceVariant),
        ],
      ),
    );
  }

  Widget _buildStatsGrid() {
    return Row(
      children: [
        Expanded(
          child: _buildStatCard(
            '420',
            'Mins Volume',
            Icons.timer,
            AppColors.primary,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildStatCard(
            '12.4k',
            'Kcal Burnt',
            Icons.local_fire_department,
            AppColors.secondary,
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard(
    String value,
    String label,
    IconData icon,
    Color color,
  ) {
    return KineticCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 16),
          Text(
            value,
            style: AppTypography.displaySmall.copyWith(
              fontSize: 28,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label.toUpperCase(),
            style: AppTypography.labelSmall.copyWith(
              fontSize: 10,
              letterSpacing: 1.5,
              color: AppColors.onSurfaceVariant,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMuscleRecoveryShortcut(BuildContext context) {
    return KineticCard(
      padding: const EdgeInsets.all(20),
      isInteractive: true,
      onTap: () => context.push('/muscle-recovery'),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.psychology, color: AppColors.primary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Muscle Recovery',
                  style: AppTypography.titleLarge.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '4 Fatigued · 11 Fresh Groups',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.onSurfaceVariant),
        ],
      ),
    );
  }
}
