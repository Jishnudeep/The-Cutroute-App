import 'package:flutter/material.dart';
import '../core/theme/colors.dart';
import '../core/theme/typography.dart';
import '../core/models/models.dart';

class ActiveWorkoutScreen extends StatefulWidget {
  const ActiveWorkoutScreen({super.key});

  @override
  State<ActiveWorkoutScreen> createState() => _ActiveWorkoutScreenState();
}

class _ActiveWorkoutScreenState extends State<ActiveWorkoutScreen> {
  int _currentExerciseIndex = 0;
  final List<bool> _completedSets = List.generate(4, (_) => false);

  @override
  Widget build(BuildContext context) {
    final routine = MockData.routines[0];
    final exercise = routine.exercises[_currentExerciseIndex];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: AppColors.onSurface),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          children: [
            Text(
              routine.name.toUpperCase(),
              style: AppTypography.labelSmall.copyWith(fontSize: 10, letterSpacing: 2, color: AppColors.onSurfaceVariant),
            ),
            Text(
              '00:24:15',
              style: AppTypography.titleLarge.copyWith(fontWeight: FontWeight.bold, color: AppColors.primary),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('FINISH', style: AppTypography.labelLarge.copyWith(color: AppColors.primary, fontWeight: FontWeight.bold)),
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
    return Container(
      height: 4,
      width: double.infinity,
      color: AppColors.surfaceContainerLow,
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: (_currentExerciseIndex + 1) / total,
        child: Container(color: AppColors.primary),
      ),
    );
  }

  Widget _buildExerciseHeader(Exercise exercise) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              exercise.muscleGroup.toUpperCase(),
              style: AppTypography.labelSmall.copyWith(color: AppColors.primary, letterSpacing: 1.5),
            ),
            const SizedBox(height: 4),
            Text(
              exercise.name,
              style: AppTypography.displaySmall.copyWith(fontSize: 28, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        IconButton(
          icon: const Icon(Icons.info_outline, color: AppColors.onSurfaceVariant),
          onPressed: () {},
        ),
      ],
    );
  }

  Widget _buildSetTable(Exercise exercise) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              SizedBox(width: 40, child: Text('SET', style: AppTypography.labelSmall.copyWith(color: AppColors.onSurfaceVariant))),
              Expanded(child: Center(child: Text('PREVIOUS', style: AppTypography.labelSmall.copyWith(color: AppColors.onSurfaceVariant)))),
              Expanded(child: Center(child: Text('WEIGHT', style: AppTypography.labelSmall.copyWith(color: AppColors.onSurfaceVariant)))),
              Expanded(child: Center(child: Text('REPS', style: AppTypography.labelSmall.copyWith(color: AppColors.onSurfaceVariant)))),
              const SizedBox(width: 40),
            ],
          ),
        ),
        const Divider(color: AppColors.outlineVariant, height: 1),
        ...List.generate(exercise.sets, (index) => _buildSetRow(index + 1, exercise)),
      ],
    );
  }

  Widget _buildSetRow(int setNum, Exercise exercise) {
    final bool isDone = _completedSets[setNum - 1];
    
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: isDone ? AppColors.primary.withValues(alpha: 0.05) : Colors.transparent,
        border: const Border(bottom: BorderSide(color: AppColors.outlineVariant, width: 0.5)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Text(
              setNum.toString(),
              style: AppTypography.bodyLarge.copyWith(fontWeight: FontWeight.bold, color: isDone ? AppColors.primary : AppColors.onSurface),
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                '${exercise.baselineWeightKg}kg x ${exercise.repsPerSet}',
                style: AppTypography.bodyMedium.copyWith(color: AppColors.onSurfaceVariant),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                '${exercise.baselineWeightKg}',
                style: AppTypography.bodyLarge.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                '${exercise.repsPerSet}',
                style: AppTypography.bodyLarge.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          GestureDetector(
            onTap: () {
              setState(() {
                _completedSets[setNum - 1] = !_completedSets[setNum - 1];
              });
            },
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: isDone ? AppColors.primary : AppColors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.check,
                color: isDone ? AppColors.onPrimary : AppColors.onSurfaceVariant.withValues(alpha: 0.3),
                size: 20,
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
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.1), width: 8),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                 SizedBox(
                  width: 124,
                  height: 124,
                  child: CircularProgressIndicator(
                    value: 0.65,
                    strokeWidth: 8,
                    color: AppColors.primary,
                    backgroundColor: Colors.transparent,
                    strokeCap: StrokeCap.round,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('REST', style: AppTypography.labelSmall.copyWith(fontSize: 10, letterSpacing: 2, color: AppColors.onSurfaceVariant)),
                    Text('00:58', style: AppTypography.displaySmall.copyWith(fontSize: 32, fontWeight: FontWeight.bold)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildTimerAction('-15s'),
              const SizedBox(width: 16),
              _buildTimerAction('+15s'),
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
        border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Text(label, style: AppTypography.labelLarge.copyWith(fontSize: 12, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildNavigationFooter(int total) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        border: const Border(top: BorderSide(color: AppColors.outlineVariant, width: 0.5)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            onPressed: _currentExerciseIndex > 0 ? () => setState(() => _currentExerciseIndex--) : null,
            icon: const Icon(Icons.arrow_back_ios, size: 20),
            color: AppColors.onSurface,
          ),
          Text(
            'EXERCISE ${_currentExerciseIndex + 1} OF $total',
            style: AppTypography.labelSmall.copyWith(letterSpacing: 1, fontWeight: FontWeight.bold),
          ),
          IconButton(
            onPressed: _currentExerciseIndex < total - 1 ? () => setState(() => _currentExerciseIndex++) : null,
            icon: const Icon(Icons.arrow_forward_ios, size: 20),
            color: AppColors.onSurface,
          ),
        ],
      ),
    );
  }
}
