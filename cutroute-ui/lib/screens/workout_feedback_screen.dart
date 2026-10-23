import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/api/api_exception.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../features/workouts/workout_models.dart';
import '../features/workouts/workout_repository.dart';

class RpeLevel {
  final String tag;
  final String title;
  final String body;
  final Color color;
  final Color accent;

  const RpeLevel({
    required this.tag,
    required this.title,
    required this.body,
    required this.color,
    required this.accent,
  });
}

class WorkoutFeedbackScreen extends ConsumerStatefulWidget {
  final FinishResult finishResult;

  const WorkoutFeedbackScreen({super.key, required this.finishResult});

  @override
  ConsumerState<WorkoutFeedbackScreen> createState() =>
      _WorkoutFeedbackScreenState();
}

class _WorkoutFeedbackScreenState extends ConsumerState<WorkoutFeedbackScreen> {
  int _selectedRpe = 7;
  final TextEditingController _notesController = TextEditingController();
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  static const Map<int, RpeLevel> _rpeLevels = {
    1: RpeLevel(
      tag: 'Barely There',
      title: 'A breath of movement.',
      body:
          'Body awake, effort minimal. Think of this as priming, not training.',
      color: Color(0xFFA7C8FF),
      accent: Color(0x35A7C8FF),
    ),
    2: RpeLevel(
      tag: 'Very Easy',
      title: 'Warm-up pace.',
      body:
          'You could carry a conversation without pause. Almost no resistance felt.',
      color: Color(0xFFA7C8FF),
      accent: Color(0x35A7C8FF),
    ),
    3: RpeLevel(
      tag: 'Easy',
      title: 'Flowing through.',
      body:
          'Movement feels light. You could go on like this for an hour without strain.',
      color: Color(0xFFA7C8FF),
      accent: Color(0x38A7C8FF),
    ),
    4: RpeLevel(
      tag: 'Moderate',
      title: 'Settled in.',
      body: 'Working, but comfortably. Breath quickens only between sets.',
      color: Color(0xFFA7C8FF),
      accent: Color(0x42A7C8FF),
    ),
    5: RpeLevel(
      tag: 'Steady Work',
      title: 'Breaking a sweat.',
      body:
          'The effort is real now. Sentences still come easily, but you\'re earning them.',
      color: Color(0xFFC0C8DD),
      accent: Color(0x40C0C8DD),
    ),
    6: RpeLevel(
      tag: 'Challenging',
      title: 'Words get shorter.',
      body: 'You\'re deliberate between reps. Mid-set chatter has disappeared.',
      color: Color(0xFFFCD09A),
      accent: Color(0x42FCD09A),
    ),
    7: RpeLevel(
      tag: 'Hard',
      title: 'Pushing through.',
      body:
          'Breathing heavy, form holding. The last reps took real effort — you\'re in the meaningful zone.',
      color: Color(0xFFFFB4A9),
      accent: Color(0x45FFB4A9),
    ),
    8: RpeLevel(
      tag: 'Very Hard',
      title: 'Form on the edge.',
      body:
          'Teeth set, breathing shallow. Each set demands full attention to keep mechanics clean.',
      color: Color(0xFFFFB4A9),
      accent: Color(0x55FFB4A9),
    ),
    9: RpeLevel(
      tag: 'Max Effort',
      title: 'Last-rep warrior.',
      body:
          'You left one in reserve, maybe. Any more weight would have broken the rep.',
      color: Color(0xFFDE7062),
      accent: Color(0x55DE7062),
    ),
    10: RpeLevel(
      tag: 'All Out',
      title: 'Empty tank.',
      body:
          'There was nothing left. If you\'d tried one more rep, it wouldn\'t have moved.',
      color: Color(0xFFDE7062),
      accent: Color(0x70DE7062),
    ),
  };

  Color _getLadderColor(int level) {
    if (level > _selectedRpe) return const Color(0xFF414753);
    final t = level / 10.0;
    if (t <= 0.5) {
      final p = t / 0.5;
      return Color.lerp(const Color(0xFFA7C8FF), const Color(0xFFFCD09A), p)!;
    } else {
      final p = (t - 0.5) / 0.5;
      return Color.lerp(const Color(0xFFFCD09A), const Color(0xFFDE7062), p)!;
    }
  }

  void _navigateAway() {
    try {
      context.go('/workouts');
    } catch (_) {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _saveFeedback() async {
    if (_isSaving) return;
    _isSaving = true;
    setState(() {
      _errorMessage = null;
    });

    final repo = ref.read(workoutRepositoryProvider);
    try {
      final noteText = _notesController.text.trim();
      await repo.submitFeedback(
        widget.finishResult.session.id,
        _selectedRpe,
        noteText.isEmpty ? null : noteText,
      );
      if (mounted) {
        _navigateAway();
      }
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        setState(() {
          _errorMessage = 'Rating already saved.';
        });
      } else {
        setState(() {
          _errorMessage = e.message;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Future<void> _discardEmptyWorkout() async {
    final repo = ref.read(workoutRepositoryProvider);
    await repo.discard(widget.finishResult.session.id);
    if (mounted) {
      _navigateAway();
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.finishResult;
    final isZeroSets = result.setsLogged == 0;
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
              const SizedBox(height: 32),

              // Metrics Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildMetricColumn(
                    'DURATION',
                    '${result.durationMinutes}',
                    'min',
                  ),
                  _buildMetricColumn('SETS', '${result.setsLogged}', 'sets'),
                ],
              ),
              const SizedBox(height: 32),

              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 24),
                  decoration: BoxDecoration(
                    color: AppColors.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline, color: AppColors.onError),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.onError,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              if (isZeroSets) ...[
                // Empty workout state
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppColors.outlineVariant.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: AppColors.warning,
                        size: 48,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No sets logged',
                        style: AppTypography.titleLarge,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'No exercise sets were logged during this session.',
                        style: AppTypography.bodyMedium.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.errorContainer,
                          foregroundColor: AppColors.onError,
                          minimumSize: const Size(double.infinity, 50),
                        ),
                        onPressed: _discardEmptyWorkout,
                        child: const Text('Discard workout'),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                // Normal RPE rating flow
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
                const SizedBox(height: 32),

                // 1-10 ladder selector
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
                            label:
                                'RPE Level $level: ${_rpeLevels[level]?.tag}',
                            selected: isSelected,
                            child: Container(
                              color: Colors.transparent,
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
                        color: AppColors.onSurfaceVariant.withValues(
                          alpha: 0.7,
                        ),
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
                const SizedBox(height: 32),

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
                  ),
                ),
                const SizedBox(height: 32),

                // Affected muscles
                if (result.muscleGroups.isNotEmpty) ...[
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
                    children: result.muscleGroups.map((mg) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: AppColors.outlineVariant.withValues(
                              alpha: 0.3,
                            ),
                          ),
                        ),
                        child: Text(
                          mg.label,
                          style: AppTypography.bodySmall.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.onSurface,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 40),
                ],

                // CTAs
                ElevatedButton(
                  onPressed: _isSaving ? null : _saveFeedback,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryContainer,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 56),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          _isSaving ? 'Saving...' : 'Save & Begin Recovery',
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.labelLarge.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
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
                    onPressed: _navigateAway,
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
