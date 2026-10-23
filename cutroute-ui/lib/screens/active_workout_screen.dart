import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/models/muscle_group.dart';
import '../features/routines/routine_models.dart';

class ActiveWorkoutScreen extends StatefulWidget {
  const ActiveWorkoutScreen({super.key});

  @override
  State<ActiveWorkoutScreen> createState() => _ActiveWorkoutScreenState();
}

class _ActiveWorkoutScreenState extends State<ActiveWorkoutScreen> {
  int _currentExerciseIndex = 0;
  final Map<String, List<bool>> _exerciseCompletedSetsMap = {};

  // Rest Timer State
  Timer? _timer;
  int _restTimeRemaining = 60; // 60s default rest time
  int _totalRestDuration = 60;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_restTimeRemaining > 0) {
        setState(() {
          _restTimeRemaining--;
        });
      } else {
        _timer?.cancel();
      }
    });
  }

  void _adjustRestTime(int seconds) {
    setState(() {
      _restTimeRemaining = (_restTimeRemaining + seconds).clamp(0, 999);
      if (_restTimeRemaining > _totalRestDuration) {
        _totalRestDuration = _restTimeRemaining;
      }
    });
    if (_restTimeRemaining > 0 && (_timer == null || !_timer!.isActive)) {
      _startTimer();
    }
  }

  String _formatTime(int totalSeconds) {
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  static const _fallbackRoutine = Routine(
    id: 'r1',
    name: 'Push Day (Hypertrophy)',
    exercises: [
      RoutineExercise(
        id: 're1',
        exerciseId: 'e1',
        name: 'Incline DB Press',
        muscleGroup: MuscleGroup.chest,
        sortOrder: 1,
        targetSets: 4,
        targetRepsMin: 10,
        startWeightKg: 32.0,
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final routine = _fallbackRoutine;
    final exercise = routine.exercises[_currentExerciseIndex];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: AppColors.onSurface),
          onPressed: () => context.pop(),
        ),
        title: Column(
          children: [
            Text(
              routine.name.toUpperCase(),
              style: AppTypography.labelSmall.copyWith(
                fontSize: 10,
                letterSpacing: 2,
                color: AppColors.onSurfaceVariant,
              ),
            ),
            Text(
              '00:24:15',
              style: AppTypography.titleLarge.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              context.go(
                '/workout-feedback',
                extra: {
                  'durationMinutes': 24,
                  'totalVolumeKg': 1955.0,
                  'setsCompleted': 7,
                  'setsTotal': 7,
                  'affectedMuscleGroups': ['Chest', 'Shoulders', 'Triceps'],
                },
              );
            },
            child: Text(
              'FINISH',
              style: AppTypography.labelLarge.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          _buildProgressBar(routine.exercises.length),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildExerciseHeader(exercise),
                  const SizedBox(height: 32),
                  _buildSetTable(exercise),
                  const SizedBox(height: 48),
                  _buildRestTimer(),
                ],
              ),
            ),
          ),
          _buildNavigationFooter(routine.exercises.length),
        ],
      ),
    );
  }

  Widget _buildProgressBar(int total) {
    final progress = (_currentExerciseIndex + 1) / total;
    return Semantics(
      label: 'Workout progress',
      value: 'Exercise ${_currentExerciseIndex + 1} of $total',
      child: Container(
        height: 4,
        width: double.infinity,
        color: AppColors.surfaceContainerLow,
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: progress,
          child: Container(color: AppColors.primary),
        ),
      ),
    );
  }

  Widget _buildExerciseHeader(RoutineExercise exercise) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              exercise.muscleGroup.label.toUpperCase(),
              style: AppTypography.labelSmall.copyWith(
                color: AppColors.primary,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              exercise.name,
              style: AppTypography.displaySmall.copyWith(
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        IconButton(
          icon: const Icon(
            Icons.info_outline,
            color: AppColors.onSurfaceVariant,
          ),
          onPressed: () {},
        ),
      ],
    );
  }

  Widget _buildSetTable(RoutineExercise exercise) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              SizedBox(
                width: 40,
                child: Text(
                  'SET',
                  style: AppTypography.labelSmall.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    'PREVIOUS',
                    style: AppTypography.labelSmall.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    'WEIGHT',
                    style: AppTypography.labelSmall.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    'REPS',
                    style: AppTypography.labelSmall.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 40),
            ],
          ),
        ),
        const Divider(color: AppColors.outlineVariant, height: 1),
        ...List.generate(
          exercise.sets,
          (index) => _buildSetRow(index + 1, exercise),
        ),
      ],
    );
  }

  Widget _buildSetRow(int setNum, RoutineExercise exercise) {
    final setsList = _exerciseCompletedSetsMap.putIfAbsent(
      exercise.exerciseId,
      () => List.filled(exercise.sets, false),
    );
    final bool isDone = setsList[setNum - 1];

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: isDone
            ? AppColors.primary.withValues(alpha: 0.05)
            : Colors.transparent,
        border: const Border(
          bottom: BorderSide(color: AppColors.outlineVariant, width: 0.5),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Text(
              setNum.toString(),
              style: AppTypography.bodyLarge.copyWith(
                fontWeight: FontWeight.bold,
                color: isDone ? AppColors.primary : AppColors.onSurface,
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                '${exercise.baselineWeightKg}kg x ${exercise.repsPerSet}',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                '${exercise.baselineWeightKg}',
                style: AppTypography.bodyLarge.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                '${exercise.repsPerSet}',
                style: AppTypography.bodyLarge.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          Semantics(
            label: 'Complete set $setNum',
            checked: isDone,
            child: GestureDetector(
              onTap: () {
                setState(() {
                  setsList[setNum - 1] = !setsList[setNum - 1];
                });
              },
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: isDone
                      ? AppColors.primary
                      : AppColors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.check,
                  color: isDone
                      ? AppColors.onPrimary
                      : AppColors.onSurfaceVariant.withValues(alpha: 0.3),
                  size: 20,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRestTimer() {
    return Center(
      child: Column(
        children: [
          Container(
            width: 140,
            height: 140,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.1),
                width: 8,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 124,
                  height: 124,
                  child: CircularProgressIndicator(
                    value: _totalRestDuration > 0
                        ? _restTimeRemaining / _totalRestDuration
                        : 0.0,
                    strokeWidth: 8,
                    color: AppColors.primary,
                    backgroundColor: Colors.transparent,
                    strokeCap: StrokeCap.round,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'REST',
                      style: AppTypography.labelSmall.copyWith(
                        fontSize: 10,
                        letterSpacing: 2,
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      _formatTime(_restTimeRemaining),
                      style: AppTypography.displaySmall.copyWith(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                button: true,
                label: 'Decrease rest timer by 15 seconds',
                child: GestureDetector(
                  onTap: () => _adjustRestTime(-15),
                  child: _buildTimerAction('-15s'),
                ),
              ),
              const SizedBox(width: 16),
              Semantics(
                button: true,
                label: 'Increase rest timer by 15 seconds',
                child: GestureDetector(
                  onTap: () => _adjustRestTime(15),
                  child: _buildTimerAction('+15s'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTimerAction(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Text(
        label,
        style: AppTypography.labelLarge.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildNavigationFooter(int total) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        border: const Border(
          top: BorderSide(color: AppColors.outlineVariant, width: 0.5),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            onPressed: _currentExerciseIndex > 0
                ? () => setState(() => _currentExerciseIndex--)
                : null,
            icon: const Icon(Icons.arrow_back_ios, size: 20),
            color: AppColors.onSurface,
          ),
          Text(
            'EXERCISE ${_currentExerciseIndex + 1} OF $total',
            style: AppTypography.labelSmall.copyWith(
              letterSpacing: 1,
              fontWeight: FontWeight.bold,
            ),
          ),
          IconButton(
            onPressed: _currentExerciseIndex < total - 1
                ? () => setState(() => _currentExerciseIndex++)
                : null,
            icon: const Icon(Icons.arrow_forward_ios, size: 20),
            color: AppColors.onSurface,
          ),
        ],
      ),
    );
  }
}
