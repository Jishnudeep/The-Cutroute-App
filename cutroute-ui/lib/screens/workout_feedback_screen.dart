import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/models/models.dart';

class RpeLevel {
  final String tag;
  final String title;
  final String body;
  final Color color;
  final Color accent;

  RpeLevel({
    required this.tag,
    required this.title,
    required this.body,
    required this.color,
    required this.accent,
  });
}

class WorkoutFeedbackScreen extends StatefulWidget {
  final int durationMinutes;
  final double totalVolumeKg;
  final int setsCompleted;
  final int setsTotal;
  final List<String> affectedMuscleGroups;

  const WorkoutFeedbackScreen({
    super.key,
    required this.durationMinutes,
    required this.totalVolumeKg,
    required this.setsCompleted,
    required this.setsTotal,
    required this.affectedMuscleGroups,
  });

  @override
  State<WorkoutFeedbackScreen> createState() => _WorkoutFeedbackScreenState();
}

class _WorkoutFeedbackScreenState extends State<WorkoutFeedbackScreen> {
  int _selectedRpe = 7;
  final TextEditingController _notesController = TextEditingController();

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  final Map<int, RpeLevel> _rpeLevels = {
    1: RpeLevel(
      tag: "Barely There",
      title: "A breath of movement.",
      body:
          "Body awake, effort minimal. Think of this as priming, not training.",
      color: const Color(0xFFA7C8FF),
      accent: const Color(0x35A7C8FF),
    ),
    2: RpeLevel(
      tag: "Very Easy",
      title: "Warm-up pace.",
      body:
          "You could carry a conversation without pause. Almost no resistance felt.",
      color: const Color(0xFFA7C8FF),
      accent: const Color(0x35A7C8FF),
    ),
    3: RpeLevel(
      tag: "Easy",
      title: "Flowing through.",
      body:
          "Movement feels light. You could go on like this for an hour without strain.",
      color: const Color(0xFFA7C8FF),
      accent: const Color(0x38A7C8FF),
    ),
    4: RpeLevel(
      tag: "Moderate",
      title: "Settled in.",
      body: "Working, but comfortably. Breath quickens only between sets.",
      color: const Color(0xFFA7C8FF),
      accent: const Color(0x42A7C8FF),
    ),
    5: RpeLevel(
      tag: "Steady Work",
      title: "Breaking a sweat.",
      body:
          "The effort is real now. Sentences still come easily, but you're earning them.",
      color: const Color(0xFFC0C8DD),
      accent: const Color(0x40C0C8DD),
    ),
    6: RpeLevel(
      tag: "Challenging",
      title: "Words get shorter.",
      body: "You're deliberate between reps. Mid-set chatter has disappeared.",
      color: const Color(0xFFFCD09A),
      accent: const Color(0x42FCD09A),
    ),
    7: RpeLevel(
      tag: "Hard",
      title: "Pushing through.",
      body:
          "Breathing heavy, form holding. The last reps took real effort — you're in the meaningful zone.",
      color: const Color(0xFFFFB4A9),
      accent: const Color(0x45FFB4A9),
    ),
    8: RpeLevel(
      tag: "Very Hard",
      title: "Form on the edge.",
      body:
          "Teeth set, breathing shallow. Each set demands full attention to keep mechanics clean.",
      color: const Color(0xFFFFB4A9),
      accent: const Color(0x55FFB4A9),
    ),
    9: RpeLevel(
      tag: "Max Effort",
      title: "Last-rep warrior.",
      body:
          "You left one in reserve, maybe. Any more weight would have broken the rep.",
      color: const Color(0xFFDE7062),
      accent: const Color(0x55DE7062),
    ),
    10: RpeLevel(
      tag: "All Out",
      title: "Empty tank.",
      body:
          "There was nothing left. If you'd tried one more rep, it wouldn't have moved.",
      color: const Color(0xFFDE7062),
      accent: const Color(0x70DE7062),
    ),
  };

  Color _getLadderColor(int level) {
    if (level > _selectedRpe) return const Color(0xFF414753);
    double t = level / 10.0;
    if (t <= 0.5) {
      double p = t / 0.5;
      return Color.lerp(const Color(0xFFA7C8FF), const Color(0xFFFCD09A), p)!;
    } else {
      double p = (t - 0.5) / 0.5;
      return Color.lerp(const Color(0xFFFCD09A), const Color(0xFFDE7062), p)!;
    }
  }

  void _saveFeedback() {
    // Add dummy record to mock storage to simulate update

    // Add feedback mock if needed, then update recovery states
    for (var muscle in widget.affectedMuscleGroups) {
      final index = MockData.muscleRecoveryStates.indexWhere(
        (element) => element.muscleGroup.toLowerCase() == muscle.toLowerCase(),
      );

      double multiplier = 1.0;
      if (_selectedRpe <= 3) {
        multiplier = 0.5;
      } else if (_selectedRpe <= 5) {
        multiplier = 0.85;
      } else if (_selectedRpe <= 7) {
        multiplier = 1.0;
      } else if (_selectedRpe == 8) {
        multiplier = 1.2;
      } else if (_selectedRpe == 9) {
        multiplier = 1.4;
      } else {
        multiplier = 1.6;
      }

      int baseHours = 48;
      if (muscle.toLowerCase() == 'quads' ||
          muscle.toLowerCase() == 'hamstrings') {
        baseHours = 72;
      } else if ([
        'biceps',
        'triceps',
        'forearms',
        'abs',
        'obliques',
        'calves',
      ].contains(muscle.toLowerCase())) {
        baseHours = 24;
      }

      // Simulate deeper fatigue by resetting recovery clock
      final updatedState = MuscleRecoveryState(
        userId: 'user_123',
        muscleGroup: muscle,
        recoveryPct: 15.0, // immediately fatigued
        lastTrainedAt: DateTime.now(),
        fullRecoveryAt: DateTime.now().add(
          Duration(hours: (baseHours * multiplier).round()),
        ),
        lastRpe: _selectedRpe,
        baseRecoveryHours: baseHours,
        effectiveRecoveryHours: baseHours * multiplier,
      );

      if (index != -1) {
        MockData.muscleRecoveryStates[index] = updatedState;
      } else {
        MockData.muscleRecoveryStates.add(updatedState);
      }
    }

    // Go back to workouts screen
    if (!mounted) return;
    context.go('/workouts');
  }

  @override
  Widget build(BuildContext context) {
    final activeLevel = _rpeLevels[_selectedRpe]!;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                    onTap: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/workouts');
                      }
                    },
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: AppColors.surfaceContainerHigh,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close,
                        color: AppColors.onSurface,
                        size: 22,
                      ),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'SESSION COMPLETE',
                        style: AppTypography.labelSmall.copyWith(
                          fontSize: 10,
                          letterSpacing: 2,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: AppColors.secondary,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Today · Completion Flow',
                            style: GoogleFonts.fraunces(
                              fontStyle: FontStyle.italic,
                              color: AppColors.onSurfaceVariant,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 40),

              // Metrics Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildMetricColumn(
                    'DURATION',
                    '${widget.durationMinutes}',
                    'min',
                  ),
                  _buildMetricColumn(
                    'VOLUME',
                    widget.totalVolumeKg.toStringAsFixed(0),
                    'kg',
                  ),
                  _buildMetricColumn(
                    'SETS',
                    '${widget.setsCompleted}',
                    '/ ${widget.setsTotal}',
                  ),
                ],
              ),
              const SizedBox(height: 48),

              // RPE editorial title
              Text(
                'RATE OF PERCEIVED EXERTION',
                style: AppTypography.labelSmall.copyWith(
                  fontSize: 10,
                  letterSpacing: 2,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 8),
              RichText(
                text: TextSpan(
                  style: AppTypography.displaySmall.copyWith(
                    fontSize: 36,
                    fontWeight: FontWeight.w900,
                    height: 1.1,
                  ),
                  children: [
                    const TextSpan(text: 'How hard\ndid that '),
                    TextSpan(
                      text: 'feel',
                      style: GoogleFonts.fraunces(
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.normal,
                        color: AppColors.primary,
                      ),
                    ),
                    const TextSpan(text: '?'),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // Huge Display Number + Halo + Descriptor block
              Stack(
                alignment: Alignment.centerLeft,
                children: [
                  // Ambient Halo
                  Positioned(
                    left: -40,
                    child: Container(
                      width: 260,
                      height: 260,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            activeLevel.accent,
                            activeLevel.accent.withValues(alpha: 0.0),
                          ],
                        ),
                      ),
                    ),
                  ),

                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      // RPE big display
                      SizedBox(
                        width: 120,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$_selectedRpe',
                              style: GoogleFonts.manrope(
                                fontSize: 130,
                                fontWeight: FontWeight.w800,
                                height: 0.95,
                                color: activeLevel.color,
                              ),
                            ),
                            Text(
                              'OUT OF TEN',
                              style: AppTypography.labelSmall.copyWith(
                                fontSize: 9,
                                letterSpacing: 1.5,
                                color: AppColors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      // Text explanation
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: activeLevel.color.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  activeLevel.tag.toUpperCase(),
                                  style: AppTypography.labelSmall.copyWith(
                                    fontSize: 9,
                                    letterSpacing: 1.5,
                                    fontWeight: FontWeight.bold,
                                    color: activeLevel.color,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                activeLevel.title,
                                style: AppTypography.titleLarge.copyWith(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                activeLevel.body,
                                style: AppTypography.bodySmall.copyWith(
                                  fontSize: 12,
                                  color: AppColors.onSurfaceVariant,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 40),

              // The 1-10 ladder selector
              Container(
                height: 80,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: List.generate(10, (index) {
                    final level = index + 1;
                    final isSelected = level == _selectedRpe;
                    final barHeight = 14.0 + (level * 4.5);
                    final color = _getLadderColor(level);

                    return Expanded(
                      child: GestureDetector(
                        onTap: () {
                          setState(() {
                            _selectedRpe = level;
                          });
                        },
                        child: Semantics(
                          button: true,
                          label: 'RPE Level $level: ${_rpeLevels[level]?.tag}',
                          selected: isSelected,
                          child: Container(
                            color: Colors.transparent, // expand hit area
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  level.toString().padLeft(2, '0'),
                                  style: GoogleFonts.inter(
                                    fontSize: 9,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    color: isSelected
                                        ? color
                                        : AppColors.outlineVariant,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  width: isSelected ? 4.0 : 2.0,
                                  height: barHeight,
                                  decoration: BoxDecoration(
                                    color: color,
                                    borderRadius: BorderRadius.circular(99),
                                    boxShadow: isSelected
                                        ? [
                                            BoxShadow(
                                              color: color.withValues(
                                                alpha: 0.6,
                                              ),
                                              blurRadius: 4.0 + level * 1.2,
                                            ),
                                          ]
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'EASY',
                    style: AppTypography.labelSmall.copyWith(
                      fontSize: 10,
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    'drag or tap',
                    style: GoogleFonts.fraunces(
                      fontStyle: FontStyle.italic,
                      fontSize: 13,
                      color: AppColors.onSurfaceVariant.withValues(alpha: 0.7),
                    ),
                  ),
                  Text(
                    'ALL OUT',
                    style: AppTypography.labelSmall.copyWith(
                      fontSize: 10,
                      color: const Color(0xFFDE7062),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 48),

              // Private Notes
              Row(
                children: [
                  const Icon(
                    Icons.lock_outline,
                    size: 14,
                    color: AppColors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'PRIVATE NOTES',
                    style: AppTypography.labelSmall.copyWith(
                      fontSize: 10,
                      letterSpacing: 2,
                      fontWeight: FontWeight.bold,
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _notesController,
                maxLines: 2,
                style: AppTypography.bodyLarge,
                decoration: InputDecoration(
                  hintText: 'What felt off? What clicked?',
                  hintStyle: AppTypography.bodyMedium.copyWith(
                    color: AppColors.outlineVariant,
                  ),
                  fillColor: Colors.transparent,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  border: const UnderlineInputBorder(
                    borderSide: BorderSide(color: AppColors.outlineVariant),
                  ),
                  enabledBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: AppColors.outlineVariant),
                  ),
                  focusedBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(
                      color: AppColors.primary,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 40),

              // Affected muscles preview list
              Text(
                'FATIGUED MUSCLES IN PROGRAM',
                style: AppTypography.labelSmall.copyWith(
                  fontSize: 10,
                  letterSpacing: 2,
                  fontWeight: FontWeight.bold,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: widget.affectedMuscleGroups.map((muscle) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: AppColors.outlineVariant.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      muscle,
                      style: AppTypography.bodySmall.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.onSurface,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 56),

              // CTAs
              ElevatedButton(
                onPressed: _saveFeedback,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryContainer,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 56),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 0,
                  shadowColor: Colors.transparent,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Save & Begin Recovery',
                      style: AppTypography.displaySmall.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward, size: 20),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: TextButton(
                  onPressed: () => context.go('/workouts'),
                  child: Text(
                    'Skip feedback',
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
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

  Widget _buildMetricColumn(String label, String value, String unit) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.labelSmall.copyWith(
            fontSize: 9,
            letterSpacing: 1.5,
            color: AppColors.onSurfaceVariant,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              value,
              style: AppTypography.displaySmall.copyWith(
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 3),
            Text(
              unit,
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
