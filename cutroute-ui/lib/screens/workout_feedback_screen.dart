import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/api/api_exception.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/widgets/confirm_destructive.dart';
import '../core/widgets/error_banner.dart';
import '../features/recovery/recovery_providers.dart';
import '../features/workouts/workout_models.dart';
import '../features/workouts/workout_progress_providers.dart';
import '../features/workouts/workout_repository.dart';
import 'workouts_routines_screen.dart';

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
  bool _isConfirmingDiscard = false;
  bool _isDiscarding = false;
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
      // No router above (a bare screen). Pop directly: maybePop would ask this
      // screen's own PopScope, which sends us back here.
      Navigator.of(context).pop();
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
      debugPrint('Submit feedback failed: $e');
      setState(() {
        if (e.statusCode == 409) {
          _errorMessage = 'Rating already saved.';
        } else {
          _errorMessage = e.userMessage;
        }
      });
    } catch (e) {
      debugPrint('Submit feedback failed: $e');
      setState(() {
        _errorMessage = userMessageFor(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Future<void> _confirmAndDiscardEmptyWorkout() async {
    if (_isDiscarding || _isConfirmingDiscard) return;
    _isConfirmingDiscard = true;
    final bool confirmed;
    try {
      confirmed = await confirmDestructive(
        context,
        title: 'Discard this workout?',
        message: "You didn't log any sets. This can't be undone.",
        confirmLabel: 'Discard workout',
      );
    } finally {
      _isConfirmingDiscard = false;
    }
    if (!confirmed || !mounted) return;
    await _discardEmptyWorkout();
  }

  /// Marks the empty workout cancelled. On failure the screen stays and says
  /// why.
  Future<void> _discardEmptyWorkout() async {
    if (_isDiscarding) return;
    setState(() {
      _isDiscarding = true;
      _errorMessage = null;
    });
    try {
      await ref
          .read(workoutRepositoryProvider)
          .discard(widget.finishResult.session.id);
      if (mounted) {
        ref.invalidate(workoutCalendarProvider);
        ref.invalidate(workoutMonthCalendarProvider);
        ref.invalidate(workoutStatsProvider);
        ref.invalidate(recoveryHistoryProvider);
        ref.invalidate(muscleRecoveryProvider);
        _navigateAway();
      }
    } catch (e) {
      debugPrint('Discard workout failed: $e');
      if (mounted) {
        setState(() => _errorMessage = userMessageFor(e));
      }
    } finally {
      if (mounted) {
        setState(() => _isDiscarding = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.finishResult;
    final isZeroSets = result.setsLogged == 0;
    final activeLevel = _rpeLevels[_selectedRpe]!;

    // The workout is already finished, so back from here goes to Workouts (not
    // out of the app, and not back into the finished workout).
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_isSaving && !_isDiscarding) _navigateAway();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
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
                              Flexible(
                                child: Text(
                                  'Today · Completion Flow',
                                  style: GoogleFonts.fraunces(
                                    fontStyle: FontStyle.italic,
                                    color: AppColors.onSurfaceVariant,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),

                // Metrics Row
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceAround,
                    spacing: 24,
                    runSpacing: 16,
                    children: [
                      _buildMetricColumn(
                        'DURATION',
                        '${result.durationMinutes}',
                        'min',
                      ),
                      _buildMetricColumn(
                        'SETS',
                        '${result.setsLogged}',
                        result.setsLogged == 1 ? 'set' : 'sets',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),

                if (_errorMessage != null) ...[
                  ErrorBanner(
                    _errorMessage!,
                    onRetry: isZeroSets ? _discardEmptyWorkout : null,
                  ),
                  const SizedBox(height: 24),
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
                            foregroundColor: AppColors.error,
                            minimumSize: const Size(double.infinity, 50),
                          ),
                          onPressed: _isDiscarding
                              ? null
                              : _confirmAndDiscardEmptyWorkout,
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
                  Text.rich(
                    TextSpan(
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
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final textScale = MediaQuery.textScalerOf(
                            context,
                          ).scale(1.0);
                          final stackVertically =
                              textScale > 1.35 || constraints.maxWidth < 300;
                          final numberBlock = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '$_selectedRpe',
                                style: GoogleFonts.manrope(
                                  // Original 130 pt at normal text; smaller only when stacked.
                                  fontSize: stackVertically ? 88 : 130,
                                  fontWeight: FontWeight.w800,
                                  height: 0.95,
                                  color: activeLevel.color,
                                ),
                              ),
                              Text(
                                'OUT OF TEN',
                                style: AppTypography.labelSmall.copyWith(
                                  fontSize: 10,
                                  letterSpacing: 1.5,
                                  color: AppColors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          );
                          final descriptorBlock = Padding(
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
                                      fontSize: 10,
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
                          );

                          if (stackVertically) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                numberBlock,
                                const SizedBox(height: 16),
                                descriptorBlock,
                              ],
                            );
                          }

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: 112,
                                ),
                                child: numberBlock,
                              ),
                              const SizedBox(width: 16),
                              Expanded(child: descriptorBlock),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),

                  // 1-10 ladder selector: single >= 48 dp tap + horizontal drag zone
                  LayoutBuilder(
                    builder: (context, constraints) {
                      int levelFromDx(double dx) {
                        final width = constraints.maxWidth;
                        if (width <= 0) return _selectedRpe;
                        final ratio = (dx / width).clamp(0.0, 0.9999);
                        return (ratio * 10).floor() + 1;
                      }

                      void selectAt(double dx) {
                        final level = levelFromDx(dx);
                        if (level != _selectedRpe) {
                          setState(() {
                            _selectedRpe = level;
                          });
                        }
                      }

                      return GestureDetector(
                        key: const Key('rpe-ladder'),
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (details) =>
                            selectAt(details.localPosition.dx),
                        onHorizontalDragStart: (details) =>
                            selectAt(details.localPosition.dx),
                        onHorizontalDragUpdate: (details) =>
                            selectAt(details.localPosition.dx),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 80),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: List.generate(10, (index) {
                              final level = index + 1;
                              final isSelected = level == _selectedRpe;
                              final barHeight = 14.0 + (level * 4.5);
                              final color = _getLadderColor(level);

                              return Expanded(
                                child: Semantics(
                                  button: true,
                                  label:
                                      'RPE Level $level: ${_rpeLevels[level]?.tag}',
                                  selected: isSelected,
                                  onTap: () => setState(() {
                                    _selectedRpe = level;
                                  }),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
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
                                              : AppColors.onSurfaceVariant,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Container(
                                        width: isSelected ? 4.0 : 2.0,
                                        height: barHeight,
                                        decoration: BoxDecoration(
                                          color: color,
                                          borderRadius: BorderRadius.circular(
                                            99,
                                          ),
                                          boxShadow: isSelected
                                              ? [
                                                  BoxShadow(
                                                    color: color.withValues(
                                                      alpha: 0.6,
                                                    ),
                                                    blurRadius:
                                                        4.0 + level * 1.2,
                                                  ),
                                                ]
                                              : null,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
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
                            color: AppColors.onSurfaceVariant,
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
                      Flexible(
                        child: Text(
                          'PRIVATE NOTES',
                          style: AppTypography.labelSmall.copyWith(
                            fontSize: 10,
                            letterSpacing: 2,
                            fontWeight: FontWeight.bold,
                            color: AppColors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Semantics(
                    label: 'Private notes',
                    child: TextField(
                      controller: _notesController,
                      maxLines: 2,
                      style: AppTypography.bodyLarge,
                      decoration: const InputDecoration(
                        labelText: 'Private notes',
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                        hintText: 'What felt off? What clicked?',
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
                      foregroundColor: AppColors.onGradient,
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
                              color: AppColors.onGradient,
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
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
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
          mainAxisSize: MainAxisSize.min,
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
