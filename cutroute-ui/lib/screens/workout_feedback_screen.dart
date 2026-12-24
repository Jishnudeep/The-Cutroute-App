import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/api_exception.dart';
import '../core/theme/orange_theme.dart';
import '../core/widgets/confirm_destructive.dart';
import '../core/widgets/error_banner.dart';
import '../core/widgets/kinetic_card.dart';
import '../features/recovery/recovery_providers.dart';
import '../features/workouts/workout_models.dart';
import '../features/workouts/workout_progress_providers.dart';
import '../features/workouts/workout_repository.dart';
import 'workouts_routines_screen.dart';

class RpeLevel {
  final String tag;
  final String title;
  final String body;

  const RpeLevel({required this.tag, required this.title, required this.body});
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
      tag: 'Barely there',
      title: 'A breath of movement.',
      body:
          'Body awake, effort minimal. Think of this as priming, not training.',
    ),
    2: RpeLevel(
      tag: 'Very easy',
      title: 'Warm-up pace.',
      body:
          'You could carry a conversation without pause. Almost no resistance felt.',
    ),
    3: RpeLevel(
      tag: 'Easy',
      title: 'Flowing through.',
      body:
          'Movement feels light. You could go on like this for an hour without strain.',
    ),
    4: RpeLevel(
      tag: 'Moderate',
      title: 'Settled in.',
      body: 'Working, but comfortably. Breath quickens only between sets.',
    ),
    5: RpeLevel(
      tag: 'Steady work',
      title: 'Breaking a sweat.',
      body:
          'The effort is real now. Sentences still come easily, but you\'re earning them.',
    ),
    6: RpeLevel(
      tag: 'Challenging',
      title: 'Words get shorter.',
      body: 'You\'re deliberate between reps. Mid-set chatter has disappeared.',
    ),
    7: RpeLevel(
      tag: 'Hard',
      title: 'Pushing through.',
      body:
          'Breathing heavy, form holding. The last reps took real effort — you\'re in the meaningful zone.',
    ),
    8: RpeLevel(
      tag: 'Very hard',
      title: 'Form on the edge.',
      body:
          'Teeth set, breathing shallow. Each set demands full attention to keep mechanics clean.',
    ),
    9: RpeLevel(
      tag: 'Max effort',
      title: 'Last-rep warrior.',
      body:
          'You left one in reserve, maybe. Any more weight would have broken the rep.',
    ),
    10: RpeLevel(
      tag: 'All out',
      title: 'Empty tank.',
      body:
          'There was nothing left. If you\'d tried one more rep, it wouldn\'t have moved.',
    ),
  };

  Color _getLadderColor(int level) {
    if (level > _selectedRpe) return OrangeColors.divider;
    return OrangeColors.accent;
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
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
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
                            'Session complete',
                            style: OrangeTypography.badge.copyWith(
                              color: OrangeColors.accent,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: const BoxDecoration(
                                  color: OrangeColors.accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Today · Completion flow',
                                  style: OrangeTypography.cardSubtitle,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),

                // Metrics Row
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceAround,
                    spacing: 24,
                    runSpacing: 16,
                    children: [
                      _buildMetricColumn(
                        'Duration',
                        '${result.durationMinutes}',
                        'min',
                      ),
                      _buildMetricColumn(
                        'Sets',
                        '${result.setsLogged}',
                        result.setsLogged == 1 ? 'set' : 'sets',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),

                if (_errorMessage != null) ...[
                  ErrorBanner(
                    _errorMessage!,
                    onRetry: isZeroSets ? _discardEmptyWorkout : null,
                  ),
                  const SizedBox(height: 24),
                ],

                if (isZeroSets) ...[
                  // Empty workout state
                  KineticCard(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.info_outline,
                          color: OrangeColors.textSecondary,
                          size: 48,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No sets logged',
                          style: OrangeTypography.screenTitle.copyWith(
                            fontSize: 20,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'No exercise sets were logged during this session.',
                          style: OrangeTypography.bodyMuted,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 24),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: OrangeColors.errorContainer,
                            foregroundColor: OrangeColors.error,
                            minimumSize: const Size(double.infinity, 50),
                            shape: const StadiumBorder(),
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
                    'Rate of perceived exertion',
                    style: OrangeTypography.cardSubtitle.copyWith(
                      color: OrangeColors.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text.rich(
                    TextSpan(
                      style: OrangeTypography.screenTitle.copyWith(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                      children: [
                        const TextSpan(text: 'How hard\ndid that '),
                        TextSpan(
                          text: 'feel',
                          style: OrangeTypography.screenTitle.copyWith(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                            color: OrangeColors.accent,
                          ),
                        ),
                        const TextSpan(text: '?'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Large Display Number + Descriptor block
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
                            style: OrangeTypography.heroNumber.copyWith(
                              fontSize: stackVertically ? 88 : 120,
                              height: 0.95,
                              color: OrangeColors.accent,
                            ),
                          ),
                          Text('Out of ten', style: OrangeTypography.chartAxis),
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
                                color: OrangeColors.raised,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                activeLevel.tag,
                                style: OrangeTypography.badge.copyWith(
                                  color: OrangeColors.accent,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              activeLevel.title,
                              style: OrangeTypography.cardTitle.copyWith(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              activeLevel.body,
                              style: OrangeTypography.cardSubtitle,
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
                            constraints: const BoxConstraints(minWidth: 112),
                            child: numberBlock,
                          ),
                          const SizedBox(width: 16),
                          Expanded(child: descriptorBlock),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 28),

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
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 2,
                                        ),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            level.toString().padLeft(2, '0'),
                                            maxLines: 1,
                                            softWrap: false,
                                            style: OrangeTypography.chartAxis
                                                .copyWith(
                                                  fontWeight: isSelected
                                                      ? FontWeight.w700
                                                      : FontWeight.w400,
                                                  color: isSelected
                                                      ? OrangeColors.accent
                                                      : OrangeColors
                                                            .textSecondary,
                                                ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Container(
                                        width: isSelected ? 6.0 : 3.0,
                                        height: barHeight,
                                        decoration: BoxDecoration(
                                          color: color,
                                          borderRadius: BorderRadius.circular(
                                            99,
                                          ),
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
                        Text('Easy', style: OrangeTypography.chartAxis),
                        Text(
                          'drag or tap',
                          style: OrangeTypography.cardSubtitle,
                        ),
                        Text('All out', style: OrangeTypography.chartAxis),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Private Notes
                  Row(
                    children: [
                      const Icon(
                        Icons.lock_outline,
                        size: 16,
                        color: OrangeColors.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Private notes',
                          style: OrangeTypography.cardSubtitle.copyWith(
                            fontWeight: FontWeight.w600,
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
                      style: OrangeTypography.body,
                      decoration: const InputDecoration(
                        labelText: 'Private notes',
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                        hintText: 'What felt off? What clicked?',
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Affected muscles
                  if (result.muscleGroups.isNotEmpty) ...[
                    Text(
                      'Fatigued muscles in program',
                      style: OrangeTypography.cardSubtitle.copyWith(
                        fontWeight: FontWeight.w600,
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
                            color: OrangeColors.card,
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: OrangeColors.divider),
                          ),
                          child: Text(mg.label, style: OrangeTypography.badge),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 32),
                  ],

                  // CTAs
                  FilledButton(
                    onPressed: _isSaving ? null : _saveFeedback,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, 56),
                      foregroundBuilder: roomForWrappedLabel,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            _isSaving ? 'Saving...' : 'Save & begin recovery',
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
                        foregroundColor: OrangeColors.textSecondary,
                      ),
                      onPressed: _navigateAway,
                      child: const Text('Skip feedback'),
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
        Text(label, style: OrangeTypography.chartAxis),
        const SizedBox(height: 4),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              value,
              style: OrangeTypography.screenTitle.copyWith(
                fontSize: 28,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 4),
            Text(unit, style: OrangeTypography.cardSubtitle),
          ],
        ),
      ],
    );
  }
}
