// Sample data, not wired to the router or the bottom bar (those open
// ComingSoonScreen). Kept in the code and replaced in a later plan.
import 'package:flutter/material.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/kinetic_card.dart';
import '../core/widgets/kinetic_bottom_nav.dart';
import '../core/widgets/kinetic_profile_avatar.dart';
import '../core/models/models.dart';

class AiReviewsHubScreen extends StatelessWidget {
  const AiReviewsHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final reviews = MockData.reviews;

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
                  'https://lh3.googleusercontent.com/aida-public/AB6AXuB_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V_u8V',
              size: 32,
            ),
            const SizedBox(width: 12),
            Text(
              'Intelligence',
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
            icon: const Icon(Icons.psychology, color: AppColors.primary),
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
            _buildHeader(),
            const SizedBox(height: 32),
            _buildActionGrid(),
            const SizedBox(height: 48),
            _buildReviewSection(
              'Daily Workout Review',
              reviews
                  .where((r) => r.reviewType == ReviewType.dailyWorkout)
                  .toList(),
              AppColors.primary,
            ),
            const SizedBox(height: 32),
            _buildReviewSection(
              'Daily Meal Review',
              reviews
                  .where((r) => r.reviewType == ReviewType.dailyMeal)
                  .toList(),
              AppColors.secondary,
            ),
            const SizedBox(height: 48),
            _buildWeeklyPerformance(),
          ],
        ),
      ),
      extendBody: true,
      bottomNavigationBar: const KineticBottomNav(currentIndex: 4),
    );
  }

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'INTELLIGENCE HUB',
          style: AppTypography.labelSmall.copyWith(
            color: AppColors.primary,
            letterSpacing: 2,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'AI Agent Reviews',
          style: AppTypography.displaySmall.copyWith(
            fontSize: 32,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Your performance, distilled through neural analysis. Precision insights for the elite athlete.',
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildActionGrid() {
    return Row(
      children: [
        Expanded(
          child: _buildActionCard(
            'Review Workout',
            'Manual Trigger',
            Icons.fitness_center,
            AppColors.primary,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildActionCard(
            'Review Meals',
            'Snapshot Audit',
            Icons.restaurant,
            AppColors.secondary,
          ),
        ),
      ],
    );
  }

  Widget _buildActionCard(
    String title,
    String subtitle,
    IconData icon,
    Color color,
  ) {
    return KineticCard(
      padding: const EdgeInsets.all(20),
      isInteractive: true,
      onTap: () {},
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              title,
              style: AppTypography.titleMedium.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle.toUpperCase(),
            style: AppTypography.labelSmall.copyWith(
              fontSize: 8,
              letterSpacing: 1.5,
              color: AppColors.onSurfaceVariant.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewSection(
    String title,
    List<AIReview> reviews,
    Color color,
  ) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                title,
                style: AppTypography.titleLarge.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'TODAY, 08:45 AM',
              style: AppTypography.labelSmall.copyWith(
                fontSize: 10,
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (reviews.isEmpty)
          _buildNoReviewPlaceholder(color)
        else
          ...reviews.map((r) => _buildReviewCard(r, color)),
      ],
    );
  }

  Widget _buildReviewCard(AIReview review, Color color) {
    return KineticCard(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        border: Border(left: BorderSide(color: color, width: 4)),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.psychology, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '"${review.reviewText}"',
                  style: AppTypography.bodyLarge.copyWith(
                    fontStyle: FontStyle.italic,
                    color: AppColors.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(child: _buildReviewStat('Intensity', 'High', color)),
              const SizedBox(width: 8),
              Expanded(child: _buildReviewStat('Consistency', '98%', color)),
              const SizedBox(width: 8),
              Expanded(child: _buildReviewStat('Focus', 'Optimal', color)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildReviewStat(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label.toUpperCase(),
              style: AppTypography.labelSmall.copyWith(
                fontSize: 8,
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: AppTypography.bodySmall.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoReviewPlaceholder(Color color) {
    return KineticCard(
      padding: const EdgeInsets.all(24),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: color.withValues(alpha: 0.4)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'No reviews generated yet.',
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeeklyPerformance() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Weekly Performance',
                style: AppTypography.titleLarge.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              'TREND ANALYSIS',
              style: AppTypography.labelSmall.copyWith(
                fontSize: 10,
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        KineticCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '9.2',
                                  style: AppTypography.displaySmall.copyWith(
                                    fontSize: 36,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.onSurface,
                                  ),
                                ),
                                TextSpan(
                                  text: '/10',
                                  style: AppTypography.displaySmall.copyWith(
                                    fontSize: 16,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: Text(
                            'Exceptional progression across all vectors this week.',
                            style: AppTypography.bodyMedium.copyWith(
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 32),
                    _buildTrendRow(
                      'Training Volume',
                      '+12%',
                      Icons.trending_up,
                      AppColors.primary,
                    ),
                    const SizedBox(height: 16),
                    _buildTrendRow(
                      'Sleep Quality',
                      '-3%',
                      Icons.trending_down,
                      AppColors.tertiary,
                    ),
                    const SizedBox(height: 16),
                    _buildTrendRow(
                      'Metabolic Rate',
                      'Stable',
                      Icons.remove,
                      AppColors.secondary,
                    ),
                  ],
                ),
              ),
              Container(
                height: 80,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      AppColors.primary.withValues(alpha: 0.1),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: CustomPaint(
                  painter: SparklinePainter(color: AppColors.primary),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTrendRow(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: AppTypography.bodyLarge,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: AppTypography.bodyLarge.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(width: 8),
            Icon(icon, size: 16, color: color),
          ],
        ),
      ],
    );
  }
}

class SparklinePainter extends CustomPainter {
  final Color color;

  SparklinePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.3)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final path = Path();
    path.moveTo(0, size.height * 0.8);
    path.quadraticBezierTo(
      size.width * 0.1,
      size.height * 0.2,
      size.width * 0.2,
      size.height * 0.6,
    );
    path.quadraticBezierTo(
      size.width * 0.3,
      size.height * 0.8,
      size.width * 0.4,
      size.height * 0.4,
    );
    path.quadraticBezierTo(
      size.width * 0.5,
      size.height * 0.2,
      size.width * 0.6,
      size.height * 0.5,
    );
    path.quadraticBezierTo(
      size.width * 0.7,
      size.height * 0.7,
      size.width * 0.8,
      size.height * 0.3,
    );
    path.quadraticBezierTo(
      size.width * 0.9,
      size.height * 0.1,
      size.width,
      size.height * 0.4,
    );

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
