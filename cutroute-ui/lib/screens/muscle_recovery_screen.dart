import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/api/api_exception.dart';
import '../core/models/muscle_group.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/error_banner.dart';
import '../features/workouts/workout_models.dart';
import '../features/workouts/workout_repository.dart';

final muscleRecoveryProvider = FutureProvider.autoDispose<List<MuscleRecovery>>(
  (ref) async {
    final repo = ref.read(workoutRepositoryProvider);
    return await repo.recovery();
  },
);

class MuscleRecoveryScreen extends ConsumerStatefulWidget {
  const MuscleRecoveryScreen({super.key});

  @override
  ConsumerState<MuscleRecoveryScreen> createState() =>
      _MuscleRecoveryScreenState();
}

class _MuscleRecoveryScreenState extends ConsumerState<MuscleRecoveryScreen> {
  bool _showSilhouette = false;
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

  MuscleRecovery _getStateForMuscle(String name, List<MuscleRecovery> states) {
    return states.firstWhere(
      (element) =>
          element.muscleGroup.label.toLowerCase() == name.toLowerCase() ||
          element.muscleGroup.key.toLowerCase() ==
              name.toLowerCase().replaceAll(' ', '_'),
      orElse: () => MuscleRecovery(
        muscleGroup: MuscleGroup.fromKey(
          name.toLowerCase().replaceAll(' ', '_'),
        ),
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

  String _computeRecommendation(List<MuscleRecovery> states) {
    final fresh = states.where((m) => m.recoveryPct >= 85.0).toList();
    final fatigued = states.where((m) => m.recoveryPct < 55.0).toList();
    if (fresh.isEmpty) return 'Active recovery or rest recommended today.';
    final freshNames = fresh
        .take(2)
        .map((m) => m.muscleGroup.label)
        .join(' & ');
    if (fatigued.isNotEmpty) {
      final fatiguedNames = fatigued
          .take(2)
          .map((m) => m.muscleGroup.label)
          .join(' & ');
      return 'Target $freshNames — spare $fatiguedNames.';
    }
    return 'Target $freshNames — all muscle groups primed.';
  }

  @override
  Widget build(BuildContext context) {
    final recoveryAsync = ref.watch(muscleRecoveryProvider);

    return recoveryAsync.when(
      loading: () => const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      ),
      error: (err, _) {
        debugPrint('Failed to load recovery: $err');
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            backgroundColor: AppColors.background,
            title: const Text('Recovery estimate'),
          ),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ErrorBanner(
                userMessageFor(err),
                onRetry: () => ref.invalidate(muscleRecoveryProvider),
              ),
            ),
          ),
        );
      },
      data: (states) {
        final state = _getStateForMuscle(_selectedMuscle, states);
        final status = _getStatusLabel(state.recoveryPct);
        final statusColor = _getStatusChipColor(status);

        // Derived statistics
        final freshCount = states.where((m) => m.recoveryPct >= 85.0).length;
        final fatiguedCount = states.where((m) => m.recoveryPct < 55.0).length;
        final recommendationText = _computeRecommendation(states);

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
                      IconButton(
                        tooltip: 'Back',
                        onPressed: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/workouts');
                          }
                        },
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.surfaceContainerHigh,
                          minimumSize: const Size(48, 48),
                        ),
                        icon: const Icon(
                          Icons.arrow_back,
                          color: AppColors.onSurface,
                          size: 22,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          'Recovery estimate',
                          textAlign: TextAlign.center,
                          style: AppTypography.titleMedium.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      Container(
                        width: 48,
                        height: 48,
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
                  Text.rich(
                    TextSpan(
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
                          state.lastTrainedAt != null
                              ? '${DateTime.now().difference(state.lastTrainedAt!).inHours}h'
                              : '--',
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
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        _buildTabButton(
                          'Anatomy',
                          _showSilhouette,
                          () => setState(() => _showSilhouette = true),
                          key: const Key('recovery-tab-anatomy'),
                        ),
                        _buildTabButton(
                          'Breakdown',
                          !_showSilhouette,
                          () => setState(() => _showSilhouette = false),
                          key: const Key('recovery-tab-breakdown'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Main View (Silhouette or Breakdown)
                  if (_showSilhouette) ...[
                    _buildSilhouetteView(states),
                  ] else ...[
                    _buildBreakdownPane(states),
                  ],

                  const SizedBox(height: 32),

                  // Computed Recommendation Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AppColors.outlineVariant.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'RECOMMENDATION',
                          style: AppTypography.labelSmall.copyWith(
                            fontSize: 10,
                            letterSpacing: 1.5,
                            color: AppColors.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          recommendationText,
                          style: AppTypography.titleLarge.copyWith(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Focus Card for Selected Muscle
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AppColors.outlineVariant.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    state.muscleGroup.label.toUpperCase(),
                                    style: AppTypography.titleLarge.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _muscleDescriptions[state.muscleGroup.key
                                            .toLowerCase()
                                            .replaceAll('_', ' ')] ??
                                        state.muscleGroup.label,
                                    style: GoogleFonts.fraunces(
                                      fontStyle: FontStyle.italic,
                                      fontSize: 13,
                                      color: AppColors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  status.toUpperCase(),
                                  style: AppTypography.labelSmall.copyWith(
                                    fontSize: 10,
                                    letterSpacing: 1.0,
                                    fontWeight: FontWeight.bold,
                                    color: statusColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.end,
                          spacing: 4,
                          children: [
                            Text(
                              '${state.recoveryPct.round()}',
                              style: AppTypography.displayLarge.copyWith(
                                fontSize: 64,
                                fontWeight: FontWeight.w900,
                                height: 0.9,
                              ),
                            ),
                            Text(
                              '%',
                              style: AppTypography.titleLarge.copyWith(
                                color: AppColors.onSurfaceVariant,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          height: 8,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: AppColors.surfaceContainerHighest,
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
                                    AppColors.getRecoveryColor(
                                      state.recoveryPct,
                                    ).withValues(alpha: 0.6),
                                    AppColors.getRecoveryColor(
                                      state.recoveryPct,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          _muscleAdvice[state.muscleGroup.key
                                  .toLowerCase()
                                  .replaceAll('_', ' ')] ??
                              'Tissue is adapting to training stress. Plan adequate rest.',
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppColors.onSurfaceVariant,
                            height: 1.5,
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
      },
    );
  }

  Widget _buildSilhouetteView(List<MuscleRecovery> states) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Expanded(child: _buildBodySide(isAnterior: true, states: states)),
            const SizedBox(width: 16),
            Expanded(child: _buildBodySide(isAnterior: false, states: states)),
          ],
        ),
      ],
    );
  }

  Widget _buildBodySide({
    required bool isAnterior,
    required List<MuscleRecovery> states,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = width * 1.8;

        return Column(
          children: [
            Text(
              isAnterior ? 'ANTERIOR' : 'POSTERIOR',
              style: AppTypography.labelSmall.copyWith(
                fontSize: 9,
                letterSpacing: 1.5,
                color: AppColors.onSurfaceVariant,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onTapUp: (details) {
                final localOffset = details.localPosition;
                final scale = height / 520.0;
                final unscaledOffset = Offset(
                  (localOffset.dx - (width - 220 * scale) / 2) / scale,
                  localOffset.dy / scale,
                );

                final tapped = _detectMuscleTapped(unscaledOffset, isAnterior);
                if (tapped != null) {
                  setState(() {
                    _selectedMuscle = tapped;
                  });
                }
              },
              child: Container(
                width: width,
                height: height,
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.outlineVariant.withValues(alpha: 0.2),
                  ),
                ),
                child: CustomPaint(
                  size: Size(width, height),
                  painter: SilhouettePainter(
                    isAnterior: isAnterior,
                    states: states,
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

  Widget _buildBreakdownPane(List<MuscleRecovery> states) {
    final sortedStates = List<MuscleRecovery>.from(states)
      ..sort((a, b) => a.recoveryPct.compareTo(b.recoveryPct));

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  'SYSTEM-WIDE RECOVERY STATUS',
                  style: AppTypography.labelSmall.copyWith(
                    fontSize: 10,
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
                Text(
                  '${sortedStates.length} GROUPS',
                  style: AppTypography.labelSmall.copyWith(
                    fontSize: 10,
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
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
                    _selectedMuscle = item.muscleGroup.label;
                    _showSilhouette = true;
                  });
                },
                child: Container(
                  color: Colors.transparent,
                  child: Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 2,
                              children: [
                                Text(
                                  item.muscleGroup.label,
                                  style: AppTypography.bodyLarge.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  _muscleDescriptions[item.muscleGroup.key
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
                            Wrap(
                              spacing: 8,
                              runSpacing: 2,
                              crossAxisAlignment: WrapCrossAlignment.center,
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
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 8,
                          runSpacing: 2,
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

  Widget _buildTabButton(
    String text,
    bool active,
    VoidCallback onTap, {
    Key? key,
  }) {
    return Semantics(
      button: true,
      selected: active,
      label: text,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: key,
          onTap: onTap,
          borderRadius: BorderRadius.circular(99),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active
                    ? AppColors.surfaceContainerHigh
                    : Colors.transparent,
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
                  color: active
                      ? AppColors.onSurface
                      : AppColors.onSurfaceVariant,
                ),
              ),
            ),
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
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 4,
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
  path.lineTo(38, 190);
  path.quadraticBezierTo(36, 206, 28, 220);
  path.lineTo(24, 260);
  path.quadraticBezierTo(20, 276, 28, 280);
  path.quadraticBezierTo(36, 280, 40, 268);
  path.lineTo(48, 228);
  path.lineTo(54, 192);
  path.lineTo(58, 152);
  path.close();
  // right arm
  path.moveTo(164, 112);
  path.quadraticBezierTo(178, 120, 180, 146);
  path.lineTo(182, 190);
  path.quadraticBezierTo(184, 206, 192, 220);
  path.lineTo(196, 260);
  path.quadraticBezierTo(200, 276, 192, 280);
  path.quadraticBezierTo(184, 280, 180, 268);
  path.lineTo(172, 228);
  path.lineTo(166, 192);
  path.lineTo(162, 152);
  path.close();
  // left leg
  path.moveTo(82, 300);
  path.lineTo(78, 350);
  path.quadraticBezierTo(74, 388, 76, 412);
  path.lineTo(78, 460);
  path.quadraticBezierTo(78, 480, 72, 496);
  path.lineTo(70, 510);
  path.quadraticBezierTo(75, 516, 92, 516);
  path.quadraticBezierTo(96, 508, 92, 496);
  path.lineTo(96, 460);
  path.quadraticBezierTo(100, 412, 102, 350);
  path.lineTo(108, 308);
  path.close();
  // right leg
  path.moveTo(138, 300);
  path.lineTo(142, 350);
  path.quadraticBezierTo(146, 388, 144, 412);
  path.lineTo(142, 460);
  path.quadraticBezierTo(142, 480, 148, 496);
  path.lineTo(150, 510);
  path.quadraticBezierTo(145, 516, 128, 516);
  path.quadraticBezierTo(124, 508, 128, 496);
  path.lineTo(124, 460);
  path.quadraticBezierTo(120, 412, 118, 350);
  path.lineTo(112, 308);
  path.close();

  return path;
}

Path _getChestPath(bool isLeft) {
  Path path = Path();
  if (isLeft) {
    path.moveTo(76, 118);
    path.quadraticBezierTo(92, 114, 108, 120);
    path.lineTo(108, 156);
    path.quadraticBezierTo(88, 160, 74, 150);
  } else {
    path.moveTo(144, 118);
    path.quadraticBezierTo(128, 114, 112, 120);
    path.lineTo(112, 156);
    path.quadraticBezierTo(132, 160, 146, 150);
  }
  path.close();
  return path;
}

Path _getAbsPath() {
  return Path()..addRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(90, 164, 40, 70),
      const Radius.circular(8),
    ),
  );
}

Path _getObliquesPath(bool isLeft) {
  Path path = Path();
  if (isLeft) {
    path.moveTo(70, 162);
    path.lineTo(86, 164);
    path.lineTo(84, 230);
    path.lineTo(74, 218);
  } else {
    path.moveTo(150, 162);
    path.lineTo(134, 164);
    path.lineTo(136, 230);
    path.lineTo(146, 218);
  }
  path.close();
  return path;
}

Path _getShoulderPath(bool isLeft) {
  final double cx = isLeft ? 56 : 164;
  return Path()
    ..addOval(Rect.fromCenter(center: Offset(cx, 122), width: 28, height: 28));
}

Path _getBicepsPath(bool isLeft) {
  final double cx = isLeft ? 48 : 172;
  return Path()
    ..addOval(Rect.fromCenter(center: Offset(cx, 158), width: 20, height: 38));
}

Path _getForearmsPath(bool isLeft) {
  final double cx = isLeft ? 38 : 182;
  return Path()
    ..addOval(Rect.fromCenter(center: Offset(cx, 210), width: 20, height: 48));
}

Path _getQuadsPath(bool isLeft) {
  Path path = Path();
  if (isLeft) {
    path.moveTo(80, 308);
    path.quadraticBezierTo(94, 304, 108, 312);
    path.lineTo(104, 400);
    path.quadraticBezierTo(92, 404, 78, 396);
  } else {
    path.moveTo(140, 308);
    path.quadraticBezierTo(126, 304, 112, 312);
    path.lineTo(116, 400);
    path.quadraticBezierTo(128, 404, 142, 396);
  }
  path.close();
  return path;
}

Path _getCalvesPath(bool isLeft, bool isAnterior) {
  final double cx = isLeft ? 84 : 136;
  return Path()
    ..addOval(Rect.fromCenter(center: Offset(cx, 440), width: 18, height: 50));
}

Path _getTrapsPath() {
  Path path = Path();
  path.moveTo(92, 92);
  path.lineTo(128, 92);
  path.lineTo(142, 114);
  path.lineTo(78, 114);
  path.close();
  return path;
}

Path _getRearDeltsPath(bool isLeft) {
  final double cx = isLeft ? 58 : 162;
  return Path()
    ..addOval(Rect.fromCenter(center: Offset(cx, 120), width: 24, height: 24));
}

Path _getLatsPath(bool isLeft) {
  Path path = Path();
  if (isLeft) {
    path.moveTo(76, 126);
    path.lineTo(104, 134);
    path.lineTo(96, 194);
    path.lineTo(70, 168);
  } else {
    path.moveTo(144, 126);
    path.lineTo(116, 134);
    path.lineTo(124, 194);
    path.lineTo(150, 168);
  }
  path.close();
  return path;
}

Path _getLowerBackPath() {
  Path path = Path();
  path.addRect(
    Rect.fromCenter(center: const Offset(110, 218), width: 36, height: 44),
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
  final List<MuscleRecovery> states;
  final String selectedMuscle;

  SilhouettePainter({
    required this.isAnterior,
    required this.states,
    required this.selectedMuscle,
  });

  MuscleRecovery _getState(String group) {
    return states.firstWhere(
      (element) =>
          element.muscleGroup.label.toLowerCase() == group.toLowerCase() ||
          element.muscleGroup.key.toLowerCase() ==
              group.toLowerCase().replaceAll(' ', '_'),
      orElse: () => MuscleRecovery(
        muscleGroup: MuscleGroup.fromKey(
          group.toLowerCase().replaceAll(' ', '_'),
        ),
        recoveryPct: 100.0,
        baseRecoveryHours: 48,
        effectiveRecoveryHours: 48,
      ),
    );
  }

  double _getOpacity(double pct) {
    return 0.55 + (1.0 - pct / 100.0) * 0.45;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.height / 520.0;
    canvas.save();
    canvas.translate((size.width - 220 * scale) / 2, 0);
    canvas.scale(scale);

    final Paint outlinePaint = Paint()
      ..color = AppColors.surfaceContainerHigh
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawPath(_getBodyOutline(), outlinePaint);

    if (isAnterior) {
      _drawMuscle(canvas, 'Chest', _getChestPath(true), true);
      _drawMuscle(canvas, 'Chest', _getChestPath(false), true);
      _drawMuscle(canvas, 'Abs', _getAbsPath(), false);
      _drawMuscle(canvas, 'Obliques', _getObliquesPath(true), true);
      _drawMuscle(canvas, 'Obliques', _getObliquesPath(false), true);
      _drawMuscle(canvas, 'Shoulders', _getShoulderPath(true), true);
      _drawMuscle(canvas, 'Shoulders', _getShoulderPath(false), true);
      _drawMuscle(canvas, 'Biceps', _getBicepsPath(true), true);
      _drawMuscle(canvas, 'Biceps', _getBicepsPath(false), true);
      _drawMuscle(canvas, 'Forearms', _getForearmsPath(true), true);
      _drawMuscle(canvas, 'Forearms', _getForearmsPath(false), true);
      _drawMuscle(canvas, 'Quads', _getQuadsPath(true), true);
      _drawMuscle(canvas, 'Quads', _getQuadsPath(false), true);
      _drawMuscle(canvas, 'Calves', _getCalvesPath(true, true), true);
      _drawMuscle(canvas, 'Calves', _getCalvesPath(false, true), true);
    } else {
      _drawMuscle(canvas, 'Traps', _getTrapsPath(), false);
      _drawMuscle(canvas, 'Rear Delts', _getRearDeltsPath(true), true);
      _drawMuscle(canvas, 'Rear Delts', _getRearDeltsPath(false), true);
      _drawMuscle(canvas, 'Lats', _getLatsPath(true), true);
      _drawMuscle(canvas, 'Lats', _getLatsPath(false), true);
      _drawMuscle(canvas, 'Lower Back', _getLowerBackPath(), false);
      _drawMuscle(canvas, 'Triceps', _getTricepsPath(true), true);
      _drawMuscle(canvas, 'Triceps', _getTricepsPath(false), true);
      _drawMuscle(canvas, 'Forearms', _getForearmsPath(true), true);
      _drawMuscle(canvas, 'Forearms', _getForearmsPath(false), true);
      _drawMuscle(canvas, 'Glutes', _getGlutesPath(true), true);
      _drawMuscle(canvas, 'Glutes', _getGlutesPath(false), true);
      _drawMuscle(canvas, 'Hamstrings', _getHamstringsPath(true), true);
      _drawMuscle(canvas, 'Hamstrings', _getHamstringsPath(false), true);
      _drawMuscle(canvas, 'Calves', _getCalvesPath(true, false), true);
      _drawMuscle(canvas, 'Calves', _getCalvesPath(false, false), true);
    }

    canvas.restore();
  }

  void _drawMuscle(Canvas canvas, String name, Path path, bool isPair) {
    final state = _getState(name);
    final isSelected = selectedMuscle.toLowerCase() == name.toLowerCase();
    final Color baseColor = AppColors.getRecoveryColor(state.recoveryPct);

    final Paint fillPaint = Paint()
      ..color = baseColor.withValues(alpha: _getOpacity(state.recoveryPct))
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    if (isSelected) {
      final Paint highlightStroke = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawPath(path, highlightStroke);
    }
  }

  @override
  bool shouldRepaint(covariant SilhouettePainter oldDelegate) {
    return oldDelegate.selectedMuscle != selectedMuscle ||
        oldDelegate.states != states ||
        oldDelegate.isAnterior != isAnterior;
  }
}
