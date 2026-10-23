import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/models/models.dart';

class MuscleRecoveryScreen extends StatefulWidget {
  const MuscleRecoveryScreen({super.key});

  @override
  State<MuscleRecoveryScreen> createState() => _MuscleRecoveryScreenState();
}

class _MuscleRecoveryScreenState extends State<MuscleRecoveryScreen> {
  bool _showSilhouette = true;
  String _selectedMuscle = 'Lats'; // Default selected muscle for Focus Card

  // Custom recovery advice dictionary
  final Map<String, String> _muscleAdvice = {
    'chest':
        'Push possible, but keep intensity moderate. Spare accessory fatigue.',
    'back':
        'Latissimus tissue is in late recovery. Choose vertical pulls over heavy rows.',
    'lats':
        'Push possible, but not optimal. Consider light accessory work or switch to fresh group.',
    'traps':
        'Upper traps fatigued. Avoid heavy overhead presses or direct shrugging today.',
    'shoulders':
        'Anterior delts partially fatigued. Keep press angles low or switch to side raises.',
    'rear delts':
        'Posterior chain is recovering. Pull-aparts are acceptable, heavy rows are not.',
    'lower back':
        'Spine stabilisers have high fatigue load. Avoid deadlifts or back squats.',
    'glutes':
        'Glutes are mostly fresh. Heavy leg compounds can be targeted safely.',
    'quads':
        'Quadriceps are fully primed. High volume squatting or leg pressing is recommended.',
    'hamstrings':
        'Posterior chain is fresh and elastic. Ready for high-intensity work.',
    'biceps':
        'Biceps are partially fatigued. Avoid heavy pull-ups; light curling is fine.',
    'triceps':
        'Triceps are in recovery window. Focus on chest work, limit direct extensions.',
    'forearms':
        'Grip strength fully restored. Ready for heavy pulling compounds.',
    'abs':
        'Core stabilisers are recovering. Focus on isometric holds rather than flexion.',
    'obliques':
        'Rotational core tissue is fresh. High stability exercises can be performed.',
    'calves': 'Calf complex is fully recovered. Ready for direct loading.',
  };

  final Map<String, String> _muscleDescriptions = {
    'chest': 'Pectorals',
    'back': 'Latissimus Dorsi',
    'lats': 'Latissimus Dorsi',
    'traps': 'Back of Neck & Upper Shoulders',
    'shoulders': 'Anterior Deltoids',
    'rear delts': 'Posterior Shoulders',
    'lower back': 'Erector Spinae',
    'glutes': 'Gluteus Maximus',
    'quads': 'Quadriceps',
    'hamstrings': 'Hamstring Complex',
    'biceps': 'Biceps Brachii',
    'triceps': 'Triceps Brachii',
    'forearms': 'Forearm Flexors',
    'abs': 'Rectus Abdominis',
    'obliques': 'External Obliques',
    'calves': 'Gastrocnemius',
  };

  MuscleRecoveryState _getStateForMuscle(String name) {
    return MockData.muscleRecoveryStates.firstWhere(
      (element) => element.muscleGroup.toLowerCase() == name.toLowerCase(),
      orElse: () => MuscleRecoveryState(
        userId: 'user_123',
        muscleGroup: name,
        recoveryPct: 100.0,
        baseRecoveryHours: 48,
        effectiveRecoveryHours: 48,
      ),
    );
  }

  String _getStatusLabel(double pct) {
    if (pct < 55.0) return 'Fatigued';
    if (pct < 85.0) return 'Recovering';
    return 'Fresh';
  }

  Color _getStatusChipColor(String status) {
    if (status == 'Fatigued') return AppColors.tertiary;
    if (status == 'Recovering') return const Color(0xFFFCD09A);
    return AppColors.secondary;
  }

  @override
  Widget build(BuildContext context) {
    final state = _getStateForMuscle(_selectedMuscle);
    final status = _getStatusLabel(state.recoveryPct);
    final statusColor = _getStatusChipColor(status);
    final textTheme = Theme.of(context).textTheme;

    // Derived statistics
    int freshCount = MockData.muscleRecoveryStates
        .where((m) => m.recoveryPct >= 85.0)
        .length;
    int fatiguedCount = MockData.muscleRecoveryStates
        .where((m) => m.recoveryPct < 55.0)
        .length;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(
            left: 24,
            right: 24,
            top: 16,
            bottom: 40,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                    onTap: () => context.go('/workouts'),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: AppColors.surfaceContainerHigh,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.arrow_back,
                        color: AppColors.onSurface,
                        size: 22,
                      ),
                    ),
                  ),
                  Text(
                    'RECOVERY ATELIER',
                    style: AppTypography.labelSmall.copyWith(
                      fontSize: 10,
                      letterSpacing: 2,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: AppColors.surfaceContainerHigh,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.info_outline,
                      color: AppColors.onSurface,
                      size: 20,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 32),

              // Headline and Description
              RichText(
                text: TextSpan(
                  style: AppTypography.displaySmall.copyWith(
                    fontSize: 40,
                    fontWeight: FontWeight.w900,
                    height: 0.95,
                  ),
                  children: [
                    const TextSpan(text: 'Where you '),
                    TextSpan(
                      text: 'are',
                      style: GoogleFonts.fraunces(
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.normal,
                        color: AppColors.primary,
                      ),
                    ),
                    const TextSpan(text: ',\nwhere to '),
                    TextSpan(
                      text: 'rest',
                      style: GoogleFonts.fraunces(
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.normal,
                        color: AppColors.tertiary,
                      ),
                    ),
                    const TextSpan(text: '.'),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Muscle recovery is tracked from your last session — intensity and volume included. Train ready tissue, spare the fatigued.',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 32),

              // Summary Stats Strip
              Row(
                children: [
                  Expanded(
                    child: _buildSummaryCard(
                      'Last Trained',
                      '18h',
                      'ago',
                      AppColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildSummaryCard(
                      'Fresh',
                      '$freshCount',
                      'groups',
                      AppColors.secondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildSummaryCard(
                      'Fatigued',
                      '$fatiguedCount',
                      'groups',
                      AppColors.tertiary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 32),

              // View Toggle
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(
                      children: [
                        _buildTabButton(
                          'Silhouette',
                          _showSilhouette,
                          () => setState(() => _showSilhouette = true),
                        ),
                        _buildTabButton(
                          'Breakdown',
                          !_showSilhouette,
                          () => setState(() => _showSilhouette = false),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Updated just now',
                        style: GoogleFonts.fraunces(
                          fontStyle: FontStyle.italic,
                          fontSize: 12,
                          color: AppColors.onSurfaceVariant.withValues(
                            alpha: 0.8,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Conditionally render Silhouette or Breakdown view
              if (_showSilhouette)
                _buildSilhouettePane(textTheme, status, statusColor)
              else
                _buildBreakdownPane(),

              const SizedBox(height: 32),

              // Tomorrow's Recommendation Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: AppColors.outlineVariant.withValues(alpha: 0.1),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "TOMORROW'S RECOMMENDATION",
                      style: AppTypography.labelSmall.copyWith(
                        fontSize: 10,
                        letterSpacing: 1.5,
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    RichText(
                      text: TextSpan(
                        style: AppTypography.titleLarge.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          height: 1.2,
                        ),
                        children: [
                          const TextSpan(text: 'Target '),
                          TextSpan(
                            text: 'Chest',
                            style: GoogleFonts.fraunces(
                              fontStyle: FontStyle.italic,
                              fontWeight: FontWeight.normal,
                              color: AppColors.secondary,
                            ),
                          ),
                          const TextSpan(text: ' & '),
                          TextSpan(
                            text: 'Shoulders',
                            style: GoogleFonts.fraunces(
                              fontStyle: FontStyle.italic,
                              fontWeight: FontWeight.normal,
                              color: AppColors.secondary,
                            ),
                          ),
                          const TextSpan(text: ' — spare the lower body.'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      "Your posterior chain absorbed the hardest effort this week. Upper-body push is the path of least interference for progression.",
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Text(
                          'BUILD ROUTINE',
                          style: AppTypography.labelSmall.copyWith(
                            fontSize: 11,
                            letterSpacing: 1.5,
                            color: AppColors.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.arrow_forward,
                          color: AppColors.primary,
                          size: 14,
                        ),
                      ],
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

  Widget _buildSilhouettePane(
    TextTheme textTheme,
    String status,
    Color statusColor,
  ) {
    return Column(
      children: [
        // Silhouette Bodies Card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildSilhouetteColumn('Anterior', true),
                  _buildSilhouetteColumn('Posterior', false),
                ],
              ),
              const SizedBox(height: 24),

              // Legend
              Column(
                children: [
                  // Gradient strip
                  Container(
                    height: 3,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFFDE7062),
                          Color(0xFFFCD09A),
                          Color(0xFFADD19A),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 5,
                            height: 5,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.tertiary,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'FATIGUED',
                            style: AppTypography.labelSmall.copyWith(
                              fontSize: 9,
                              color: AppColors.tertiary,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'RECOVERING',
                        style: AppTypography.labelSmall.copyWith(
                          fontSize: 9,
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                      Row(
                        children: [
                          Text(
                            'FRESH',
                            style: AppTypography.labelSmall.copyWith(
                              fontSize: 9,
                              color: AppColors.secondary,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Container(
                            width: 5,
                            height: 5,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.secondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Focus Card
        _buildFocusCard(status, statusColor),
      ],
    );
  }

  Widget _buildFocusCard(String status, Color statusColor) {
    final state = _getStateForMuscle(_selectedMuscle);
    final hoursSince = state.lastTrainedAt != null
        ? '${DateTime.now().difference(state.lastTrainedAt!).inHours}h'
        : '--h';
    final hoursFull =
        state.fullRecoveryAt != null &&
            state.fullRecoveryAt!.isAfter(DateTime.now())
        ? 'in ${state.fullRecoveryAt!.difference(DateTime.now()).inHours}h'
        : 'Fully recovered';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'IN FOCUS',
            style: AppTypography.labelSmall.copyWith(
              fontSize: 10,
              letterSpacing: 2,
              color: AppColors.onSurfaceVariant,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _selectedMuscle,
                style: AppTypography.displaySmall.copyWith(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  status.toUpperCase(),
                  style: AppTypography.labelSmall.copyWith(
                    fontSize: 9,
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Percentage Text
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${state.recoveryPct.round()}',
                style: AppTypography.displayLarge.copyWith(
                  fontSize: 56,
                  height: 1.0,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '%',
                style: AppTypography.titleLarge.copyWith(
                  fontSize: 20,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'RECOVERED',
                style: AppTypography.labelSmall.copyWith(
                  fontSize: 10,
                  letterSpacing: 1.5,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Progress Bar
          Container(
            height: 6,
            width: double.infinity,
            decoration: BoxDecoration(
              color: AppColors.surfaceContainer,
              borderRadius: BorderRadius.circular(99),
            ),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: state.recoveryPct / 100.0,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(99),
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFFDE7062),
                      AppColors.getRecoveryColor(state.recoveryPct),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Stats
          _buildFocusDetailRow('Last Trained', hoursSince),
          const Divider(
            color: AppColors.outlineVariant,
            height: 1,
            thickness: 0.5,
          ),
          _buildFocusDetailRow('Estimated Full', hoursFull),
          const Divider(
            color: AppColors.outlineVariant,
            height: 1,
            thickness: 0.5,
          ),
          _buildFocusDetailRow(
            'Last Effort',
            state.lastRpe != null ? '${state.lastRpe}/10' : '--/10',
          ),
          const SizedBox(height: 24),

          // Advisory Card Inside Focus
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.psychology,
                  color: AppColors.primary,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RichText(
                        text: TextSpan(
                          style: AppTypography.bodySmall.copyWith(
                            fontSize: 13,
                            color: AppColors.onSurfaceVariant,
                            height: 1.4,
                          ),
                          children: [
                            TextSpan(
                              text:
                                  '${_muscleAdvice[state.muscleGroup.toLowerCase().replaceAll('_', ' ')] ?? "Train when ready."} ',
                              style: GoogleFonts.fraunces(
                                fontStyle: FontStyle.italic,
                                color: AppColors.onSurface,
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
        ],
      ),
    );
  }

  Widget _buildFocusDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label.toUpperCase(),
            style: AppTypography.labelSmall.copyWith(
              fontSize: 9,
              letterSpacing: 1.5,
              color: AppColors.onSurfaceVariant,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            value,
            style: AppTypography.bodyMedium.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSilhouetteColumn(String label, bool isAnterior) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = (constraints.maxWidth > 140.0)
            ? 140.0
            : constraints.maxWidth;
        final double height = width * (356.0 / 140.0);

        return Column(
          children: [
            Text(
              label.toUpperCase(),
              style: AppTypography.labelSmall.copyWith(
                fontSize: 9,
                letterSpacing: 1.5,
                color: AppColors.onSurfaceVariant,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onTapDown: (details) {
                final Offset localOffset = details.localPosition;
                final double scaleX = width / 220.0;
                final double scaleY = height / 560.0;
                final Offset normalizedOffset = Offset(
                  localOffset.dx / scaleX,
                  localOffset.dy / scaleY,
                );

                final tappedMuscle = _detectMuscleTapped(
                  normalizedOffset,
                  isAnterior,
                );
                if (tappedMuscle != null) {
                  setState(() {
                    _selectedMuscle = tappedMuscle;
                  });
                }
              },
              child: Semantics(
                label:
                    '$label muscle recovery silhouette diagram. Tap parts to select muscle in focus.',
                child: CustomPaint(
                  size: Size(width, height),
                  painter: SilhouettePainter(
                    isAnterior: isAnterior,
                    states: MockData.muscleRecoveryStates,
                    selectedMuscle: _selectedMuscle,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  String? _detectMuscleTapped(Offset localOffset, bool isAnterior) {
    if (isAnterior) {
      if (_getShoulderPath(true).contains(localOffset) ||
          _getShoulderPath(false).contains(localOffset)) {
        return 'Shoulders';
      }
      if (_getChestPath(true).contains(localOffset) ||
          _getChestPath(false).contains(localOffset)) {
        return 'Chest';
      }
      if (_getAbsPath().contains(localOffset)) {
        return 'Abs';
      }
      if (_getObliquesPath(true).contains(localOffset) ||
          _getObliquesPath(false).contains(localOffset)) {
        return 'Obliques';
      }
      if (_getBicepsPath(true).contains(localOffset) ||
          _getBicepsPath(false).contains(localOffset)) {
        return 'Biceps';
      }
      if (_getForearmsPath(true).contains(localOffset) ||
          _getForearmsPath(false).contains(localOffset)) {
        return 'Forearms';
      }
      if (_getQuadsPath(true).contains(localOffset) ||
          _getQuadsPath(false).contains(localOffset)) {
        return 'Quads';
      }
      if (_getCalvesPath(true, true).contains(localOffset) ||
          _getCalvesPath(false, true).contains(localOffset)) {
        return 'Calves';
      }
    } else {
      if (_getTrapsPath().contains(localOffset)) {
        return 'Traps';
      }
      if (_getRearDeltsPath(true).contains(localOffset) ||
          _getRearDeltsPath(false).contains(localOffset)) {
        return 'Rear Delts';
      }
      if (_getLatsPath(true).contains(localOffset) ||
          _getLatsPath(false).contains(localOffset)) {
        return 'Lats';
      }
      if (_getLowerBackPath().contains(localOffset)) {
        return 'Lower Back';
      }
      if (_getTricepsPath(true).contains(localOffset) ||
          _getTricepsPath(false).contains(localOffset)) {
        return 'Triceps';
      }
      if (_getForearmsPath(true).contains(localOffset) ||
          _getForearmsPath(false).contains(localOffset)) {
        return 'Forearms';
      }
      if (_getGlutesPath(true).contains(localOffset) ||
          _getGlutesPath(false).contains(localOffset)) {
        return 'Glutes';
      }
      if (_getHamstringsPath(true).contains(localOffset) ||
          _getHamstringsPath(false).contains(localOffset)) {
        return 'Hamstrings';
      }
      if (_getCalvesPath(true, false).contains(localOffset) ||
          _getCalvesPath(false, false).contains(localOffset)) {
        return 'Calves';
      }
    }
    return null;
  }

  Widget _buildBreakdownPane() {
    final sortedStates = List<MuscleRecoveryState>.from(
      MockData.muscleRecoveryStates,
    )..sort((a, b) => a.recoveryPct.compareTo(b.recoveryPct));

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'BREAKDOWN',
                    style: AppTypography.labelSmall.copyWith(
                      fontSize: 10,
                      letterSpacing: 2,
                      color: AppColors.onSurfaceVariant,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'By Muscle Group',
                    style: AppTypography.titleLarge.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Text(
                'sorted by fatigue',
                style: GoogleFonts.fraunces(
                  fontStyle: FontStyle.italic,
                  fontSize: 13,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: sortedStates.length,
            separatorBuilder: (context, index) => const SizedBox(height: 20),
            itemBuilder: (context, index) {
              final item = sortedStates[index];
              final statusStr = _getStatusLabel(item.recoveryPct);
              final itemColor = AppColors.getRecoveryColor(item.recoveryPct);
              final detailHours = item.lastTrainedAt != null
                  ? '${DateTime.now().difference(item.lastTrainedAt!).inHours}h since session'
                  : 'Not trained yet';
              final recoveryTime =
                  item.fullRecoveryAt != null &&
                      item.fullRecoveryAt!.isAfter(DateTime.now())
                  ? 'Full in ${item.fullRecoveryAt!.difference(DateTime.now()).inHours}h'
                  : 'Ready';

              return GestureDetector(
                onTap: () {
                  setState(() {
                    _selectedMuscle = item.muscleGroup;
                    _showSilhouette = true; // Go back to view it highlighted
                  });
                },
                child: Container(
                  color: Colors.transparent,
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Text(
                                item.muscleGroup,
                                style: AppTypography.bodyLarge.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _muscleDescriptions[item.muscleGroup
                                        .toLowerCase()
                                        .replaceAll('_', ' ')] ??
                                    '',
                                style: GoogleFonts.fraunces(
                                  fontStyle: FontStyle.italic,
                                  fontSize: 11,
                                  color: AppColors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: _getStatusChipColor(
                                    statusStr,
                                  ).withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  statusStr.toUpperCase(),
                                  style: AppTypography.labelSmall.copyWith(
                                    fontSize: 8,
                                    letterSpacing: 1.0,
                                    fontWeight: FontWeight.bold,
                                    color: _getStatusChipColor(statusStr),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${item.recoveryPct.round()}%',
                                style: AppTypography.titleLarge.copyWith(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: itemColor,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 6,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceContainer,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: item.recoveryPct / 100.0,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(99),
                              gradient: LinearGradient(
                                colors: [
                                  itemColor.withValues(alpha: 0.6),
                                  itemColor,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$detailHours · effort ${item.lastRpe ?? "--"}/10',
                            style: AppTypography.bodySmall.copyWith(
                              fontSize: 11,
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            recoveryTime,
                            style: AppTypography.bodySmall.copyWith(
                              fontSize: 11,
                              color: item.recoveryPct >= 85.0
                                  ? AppColors.secondary
                                  : AppColors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton(String text, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: active ? AppColors.surfaceContainerHigh : Colors.transparent,
          borderRadius: BorderRadius.circular(99),
          border: active
              ? Border.all(color: AppColors.outlineVariant)
              : Border.all(color: Colors.transparent),
        ),
        child: Text(
          text,
          style: AppTypography.labelLarge.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: active ? AppColors.onSurface : AppColors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryCard(
    String title,
    String value,
    String unit,
    Color valueColor,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: AppTypography.labelSmall.copyWith(
              fontSize: 9,
              letterSpacing: 1.5,
              color: AppColors.onSurfaceVariant,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: AppTypography.displaySmall.copyWith(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: valueColor == AppColors.onSurfaceVariant
                      ? null
                      : valueColor,
                ),
              ),
              const SizedBox(width: 2),
              Text(
                unit,
                style: AppTypography.bodySmall.copyWith(
                  fontSize: 9,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// Path helper definitions to share between painter and hit tester
Path _getBodyOutline() {
  Path path = Path();
  // head
  path.addOval(
    Rect.fromCenter(center: const Offset(110, 48), width: 60, height: 68),
  );
  // neck
  path.moveTo(95, 78);
  path.quadraticBezierTo(110, 90, 125, 78);
  path.lineTo(128, 100);
  path.quadraticBezierTo(110, 108, 92, 100);
  path.close();
  // torso
  path.moveTo(68, 108);
  path.quadraticBezierTo(78, 104, 92, 102);
  path.lineTo(128, 102);
  path.quadraticBezierTo(142, 104, 152, 108);
  path.lineTo(156, 188);
  path.quadraticBezierTo(156, 228, 144, 262);
  path.lineTo(138, 300);
  path.quadraticBezierTo(130, 308, 110, 308);
  path.quadraticBezierTo(90, 308, 82, 300);
  path.lineTo(76, 262);
  path.quadraticBezierTo(64, 228, 64, 188);
  path.close();
  // left arm
  path.moveTo(56, 112);
  path.quadraticBezierTo(42, 120, 40, 146);
  path.lineTo(42, 210);
  path.quadraticBezierTo(44, 244, 36, 278);
  path.quadraticBezierTo(30, 310, 32, 342);
  path.quadraticBezierTo(35, 358, 44, 362);
  path.quadraticBezierTo(54, 358, 56, 340);
  path.lineTo(60, 278);
  path.quadraticBezierTo(68, 240, 68, 206);
  path.lineTo(68, 140);
  path.quadraticBezierTo(66, 120, 56, 112);
  path.close();
  // right arm
  path.moveTo(164, 112);
  path.quadraticBezierTo(178, 120, 180, 146);
  path.lineTo(178, 210);
  path.quadraticBezierTo(176, 244, 184, 278);
  path.quadraticBezierTo(190, 310, 188, 342);
  path.quadraticBezierTo(185, 358, 176, 362);
  path.quadraticBezierTo(166, 358, 164, 340);
  path.lineTo(160, 278);
  path.quadraticBezierTo(152, 240, 152, 206);
  path.lineTo(152, 140);
  path.quadraticBezierTo(154, 120, 164, 112);
  path.close();
  // left leg
  path.moveTo(85, 306);
  path.lineTo(82, 380);
  path.quadraticBezierTo(80, 440, 76, 490);
  path.quadraticBezierTo(74, 528, 80, 546);
  path.quadraticBezierTo(92, 552, 98, 546);
  path.quadraticBezierTo(104, 528, 106, 490);
  path.quadraticBezierTo(110, 440, 112, 380);
  path.lineTo(110, 306);
  path.close();
  // right leg
  path.moveTo(135, 306);
  path.lineTo(138, 380);
  path.quadraticBezierTo(140, 440, 144, 490);
  path.quadraticBezierTo(146, 528, 140, 546);
  path.quadraticBezierTo(128, 552, 122, 546);
  path.quadraticBezierTo(116, 528, 114, 490);
  path.quadraticBezierTo(110, 440, 108, 380);
  path.lineTo(110, 306);
  path.close();
  return path;
}

Path _getShoulderPath(bool isLeft) {
  final double cx = isLeft ? 72 : 148;
  return Path()
    ..addOval(Rect.fromCenter(center: Offset(cx, 118), width: 32, height: 26));
}

Path _getChestPath(bool isLeft) {
  Path path = Path();
  if (isLeft) {
    path.moveTo(83, 118);
    path.quadraticBezierTo(108, 116, 108, 118);
    path.lineTo(108, 158);
    path.quadraticBezierTo(95, 168, 83, 158);
  } else {
    path.moveTo(137, 118);
    path.quadraticBezierTo(112, 116, 112, 118);
    path.lineTo(112, 158);
    path.quadraticBezierTo(125, 168, 137, 158);
  }
  path.close();
  return path;
}

Path _getAbsPath() {
  Path path = Path();
  path.addRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(99, 170, 22, 16),
      const Radius.circular(3),
    ),
  );
  path.addRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(99, 190, 22, 16),
      const Radius.circular(3),
    ),
  );
  path.addRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(99, 210, 22, 16),
      const Radius.circular(3),
    ),
  );
  return path;
}

Path _getObliquesPath(bool isLeft) {
  Path path = Path();
  if (isLeft) {
    path.moveTo(82, 172);
    path.quadraticBezierTo(95, 175, 96, 200);
    path.lineTo(94, 240);
    path.quadraticBezierTo(84, 230, 80, 210);
  } else {
    path.moveTo(138, 172);
    path.quadraticBezierTo(125, 175, 124, 200);
    path.lineTo(126, 240);
    path.quadraticBezierTo(136, 230, 140, 210);
  }
  path.close();
  return path;
}

Path _getBicepsPath(bool isLeft) {
  final double cx = isLeft ? 49 : 171;
  return Path()
    ..addOval(Rect.fromCenter(center: Offset(cx, 170), width: 20, height: 40));
}

Path _getForearmsPath(bool isLeft) {
  final double cx = isLeft ? 45 : 175;
  return Path()
    ..addOval(Rect.fromCenter(center: Offset(cx, 238), width: 18, height: 48));
}

Path _getQuadsPath(bool isLeft) {
  Path path = Path();
  if (isLeft) {
    path.moveTo(85, 315);
    path.quadraticBezierTo(95, 318, 96, 345);
    path.lineTo(94, 410);
    path.quadraticBezierTo(85, 405, 83, 380);
  } else {
    path.moveTo(135, 315);
    path.quadraticBezierTo(125, 318, 124, 345);
    path.lineTo(126, 410);
    path.quadraticBezierTo(135, 405, 137, 380);
  }
  path.close();
  return path;
}

Path _getCalvesPath(bool isLeft, bool isAnterior) {
  final double cx = isLeft ? 90 : 130;
  final double rx = isAnterior ? 14 : 16;
  final double ry = isAnterior ? 44 : 56;
  return Path()
    ..addOval(Rect.fromCenter(center: Offset(cx, 465), width: rx, height: ry));
}

Path _getTrapsPath() {
  Path path = Path();
  path.moveTo(92, 100);
  path.quadraticBezierTo(110, 112, 128, 100);
  path.lineTo(120, 138);
  path.quadraticBezierTo(110, 142, 100, 138);
  path.close();
  return path;
}

Path _getRearDeltsPath(bool isLeft) {
  final double cx = isLeft ? 72 : 148;
  return Path()
    ..addOval(Rect.fromCenter(center: Offset(cx, 118), width: 32, height: 26));
}

Path _getLatsPath(bool isLeft) {
  Path path = Path();
  if (isLeft) {
    path.moveTo(82, 128);
    path.quadraticBezierTo(96, 134, 100, 160);
    path.lineTo(95, 220);
    path.quadraticBezierTo(80, 220, 74, 200);
    path.lineTo(70, 160);
    path.quadraticBezierTo(72, 140, 82, 128);
  } else {
    path.moveTo(138, 128);
    path.quadraticBezierTo(124, 134, 120, 160);
    path.lineTo(125, 220);
    path.quadraticBezierTo(140, 220, 146, 200);
    path.lineTo(150, 160);
    path.quadraticBezierTo(148, 140, 138, 128);
  }
  path.close();
  return path;
}

Path _getLowerBackPath() {
  Path path = Path();
  path.addRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(95, 228, 30, 40),
      const Radius.circular(6),
    ),
  );
  return path;
}

Path _getTricepsPath(bool isLeft) {
  final double cx = isLeft ? 49 : 171;
  return Path()
    ..addOval(Rect.fromCenter(center: Offset(cx, 170), width: 20, height: 44));
}

Path _getGlutesPath(bool isLeft) {
  Path path = Path();
  if (isLeft) {
    path.moveTo(86, 278);
    path.quadraticBezierTo(110, 270, 110, 278);
    path.lineTo(110, 318);
    path.quadraticBezierTo(95, 322, 82, 314);
  } else {
    path.moveTo(134, 278);
    path.quadraticBezierTo(110, 270, 110, 278);
    path.lineTo(110, 318);
    path.quadraticBezierTo(125, 322, 138, 314);
  }
  path.close();
  return path;
}

Path _getHamstringsPath(bool isLeft) {
  Path path = Path();
  if (isLeft) {
    path.moveTo(85, 322);
    path.quadraticBezierTo(95, 324, 96, 350);
    path.lineTo(94, 410);
    path.quadraticBezierTo(85, 405, 83, 385);
  } else {
    path.moveTo(135, 322);
    path.quadraticBezierTo(125, 324, 124, 350);
    path.lineTo(126, 410);
    path.quadraticBezierTo(135, 405, 137, 385);
  }
  path.close();
  return path;
}

class SilhouettePainter extends CustomPainter {
  final bool isAnterior;
  final List<MuscleRecoveryState> states;
  final String selectedMuscle;

  SilhouettePainter({
    required this.isAnterior,
    required this.states,
    required this.selectedMuscle,
  });

  MuscleRecoveryState _getState(String group) {
    return states.firstWhere(
      (element) => element.muscleGroup.toLowerCase() == group.toLowerCase(),
      orElse: () => MuscleRecoveryState(
        userId: 'user_123',
        muscleGroup: group,
        recoveryPct: 100.0,
        baseRecoveryHours: 48,
        effectiveRecoveryHours: 48,
      ),
    );
  }

  double _getOpacity(double pct) {
    return 0.55 + (1.0 - pct / 100.0) * 0.45;
  }

  void _paintMuscle(Canvas canvas, Path path, String group, Paint paint) {
    final state = _getState(group);
    final color = AppColors.getRecoveryColor(state.recoveryPct);
    final isSelected = selectedMuscle.toLowerCase() == group.toLowerCase();

    paint.color = color.withValues(alpha: _getOpacity(state.recoveryPct));
    paint.style = PaintingStyle.fill;
    canvas.drawPath(path, paint);

    if (isSelected) {
      // Highlight outline for selected muscle group
      final highlightPaint = Paint()
        ..color = AppColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawPath(path, highlightPaint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    // scale transform from 220x560 viewport
    canvas.save();
    canvas.scale(size.width / 220.0, size.height / 560.0);

    // Body silhouette base strokes
    final outlinePaint = Paint()
      ..color = AppColors.outlineVariant.withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;

    final fillPaint = Paint()
      ..color = AppColors.surfaceContainerLow
      ..style = PaintingStyle.fill;

    final bodyOutline = _getBodyOutline();
    canvas.drawPath(bodyOutline, fillPaint);
    canvas.drawPath(bodyOutline, outlinePaint);

    final musclePaint = Paint();

    if (isAnterior) {
      // Shoulders
      _paintMuscle(canvas, _getShoulderPath(true), 'Shoulders', musclePaint);
      _paintMuscle(canvas, _getShoulderPath(false), 'Shoulders', musclePaint);

      // Chest
      _paintMuscle(canvas, _getChestPath(true), 'Chest', musclePaint);
      _paintMuscle(canvas, _getChestPath(false), 'Chest', musclePaint);

      // Abs
      _paintMuscle(canvas, _getAbsPath(), 'Abs', musclePaint);

      // Obliques
      _paintMuscle(canvas, _getObliquesPath(true), 'Obliques', musclePaint);
      _paintMuscle(canvas, _getObliquesPath(false), 'Obliques', musclePaint);

      // Biceps
      _paintMuscle(canvas, _getBicepsPath(true), 'Biceps', musclePaint);
      _paintMuscle(canvas, _getBicepsPath(false), 'Biceps', musclePaint);

      // Forearms
      _paintMuscle(canvas, _getForearmsPath(true), 'Forearms', musclePaint);
      _paintMuscle(canvas, _getForearmsPath(false), 'Forearms', musclePaint);

      // Quads
      _paintMuscle(canvas, _getQuadsPath(true), 'Quads', musclePaint);
      _paintMuscle(canvas, _getQuadsPath(false), 'Quads', musclePaint);

      // Calves
      _paintMuscle(canvas, _getCalvesPath(true, true), 'Calves', musclePaint);
      _paintMuscle(canvas, _getCalvesPath(false, true), 'Calves', musclePaint);
    } else {
      // Traps
      _paintMuscle(canvas, _getTrapsPath(), 'Traps', musclePaint);

      // Rear Delts
      _paintMuscle(canvas, _getRearDeltsPath(true), 'Rear Delts', musclePaint);
      _paintMuscle(canvas, _getRearDeltsPath(false), 'Rear Delts', musclePaint);

      // Lats
      _paintMuscle(canvas, _getLatsPath(true), 'Lats', musclePaint);
      _paintMuscle(canvas, _getLatsPath(false), 'Lats', musclePaint);

      // Lower Back
      _paintMuscle(canvas, _getLowerBackPath(), 'Lower Back', musclePaint);

      // Triceps
      _paintMuscle(canvas, _getTricepsPath(true), 'Triceps', musclePaint);
      _paintMuscle(canvas, _getTricepsPath(false), 'Triceps', musclePaint);

      // Forearms
      _paintMuscle(canvas, _getForearmsPath(true), 'Forearms', musclePaint);
      _paintMuscle(canvas, _getForearmsPath(false), 'Forearms', musclePaint);

      // Glutes
      _paintMuscle(canvas, _getGlutesPath(true), 'Glutes', musclePaint);
      _paintMuscle(canvas, _getGlutesPath(false), 'Glutes', musclePaint);

      // Hamstrings
      _paintMuscle(canvas, _getHamstringsPath(true), 'Hamstrings', musclePaint);
      _paintMuscle(
        canvas,
        _getHamstringsPath(false),
        'Hamstrings',
        musclePaint,
      );

      // Calves
      _paintMuscle(canvas, _getCalvesPath(true, false), 'Calves', musclePaint);
      _paintMuscle(canvas, _getCalvesPath(false, false), 'Calves', musclePaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant SilhouettePainter oldDelegate) {
    return oldDelegate.isAnterior != isAnterior ||
        oldDelegate.selectedMuscle != selectedMuscle ||
        oldDelegate.states != states;
  }
}
