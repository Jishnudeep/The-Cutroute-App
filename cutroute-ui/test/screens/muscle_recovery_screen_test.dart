import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/muscle_recovery_screen.dart';

class MockWorkoutRepository extends Mock implements WorkoutRepository {}

void main() {
  group('MuscleRecoveryScreen', () {
    late MockWorkoutRepository mockRepo;

    final recovery16 = MuscleGroup.values.map((mg) {
      return MuscleRecovery(
        muscleGroup: mg,
        recoveryPct: 85.0,
        baseRecoveryHours: 48,
        effectiveRecoveryHours: 48.0,
      );
    }).toList();

    setUp(() {
      mockRepo = MockWorkoutRepository();
      when(() => mockRepo.recovery()).thenAnswer((_) async => recovery16);
    });

    testWidgets(
      'renders 16 groups from the stub with the label "Recovery estimate"',
      (tester) async {
        final container = ProviderContainer(
          overrides: [workoutRepositoryProvider.overrideWithValue(mockRepo)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: MuscleRecoveryScreen()),
          ),
        );
        await tester.pumpAndSettle();

        // Check label
        expect(find.text('Recovery estimate'), findsOneWidget);

        // Check all 16 muscle group labels
        for (final mg in MuscleGroup.values) {
          expect(find.text(mg.label), findsAtLeastNWidgets(1));
        }
      },
    );
  });
}
