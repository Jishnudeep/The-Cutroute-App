import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/fake_profile_repository.dart';

class MockRoutineRepository extends Mock implements RoutineRepository {}

class MockWorkoutRepository extends Mock implements WorkoutRepository {}

void main() {
  group('WorkoutsRoutinesScreen', () {
    late MockRoutineRepository mockRepo;
    late MockWorkoutRepository mockWorkoutRepo;

    setUp(() {
      mockRepo = MockRoutineRepository();
      mockWorkoutRepo = MockWorkoutRepository();
      when(() => mockWorkoutRepo.active()).thenAnswer((_) async => null);
      when(() => mockWorkoutRepo.calendar(any())).thenAnswer((_) async => []);
    });

    Widget createTestWidget() {
      return ProviderScope(
        overrides: [
          routineRepositoryProvider.overrideWithValue(mockRepo),
          workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
          profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
        ],
        child: const MaterialApp(home: WorkoutsRoutinesScreen()),
      );
    }

    testWidgets(
      'shows error state with "Try again" button when repository throws',
      (tester) async {
        when(
          () => mockRepo.list(),
        ).thenThrow(const ApiException(500, 'Failed to fetch routines'));

        await tester.pumpWidget(createTestWidget());
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Something went wrong on our side. Please try again in a moment.',
          ),
          findsOneWidget,
        );
        expect(find.text('Try again'), findsOneWidget);

        // Verify retry
        when(() => mockRepo.list()).thenAnswer(
          (_) async => [const Routine(id: 'r-1', name: 'Upper Body')],
        );

        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();

        expect(find.text('Upper Body'), findsOneWidget);
      },
    );

    testWidgets('shows one add control while there are no routines', (
      tester,
    ) async {
      when(() => mockRepo.list()).thenAnswer((_) async => []);

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Add new routine'), findsOneWidget);
      expect(find.text('Add'), findsNothing);
    });

    testWidgets('shows the header Add link once routines exist', (
      tester,
    ) async {
      when(
        () => mockRepo.list(),
      ).thenAnswer((_) async => [const Routine(id: 'r-1', name: 'Upper Body')]);

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Add'), findsOneWidget);
      expect(find.text('Add new routine'), findsNothing);
    });

    testWidgets(
      'tapping a routine opens a preview with "Start workout" button',
      (tester) async {
        when(() => mockRepo.list()).thenAnswer(
          (_) async => [
            const Routine(
              id: 'r-1',
              name: 'Push Day',
              exercises: [
                RoutineExercise(
                  id: 're-1',
                  exerciseId: 'ex-1',
                  name: 'Bench Press',
                  muscleGroup: MuscleGroup.chest,
                  sortOrder: 1,
                  targetSets: 3,
                ),
              ],
            ),
          ],
        );

        await tester.pumpWidget(createTestWidget());
        await tester.pumpAndSettle();

        expect(find.text('Push Day'), findsOneWidget);
        expect(find.text('1 exercise'), findsOneWidget);

        // Tap routine
        await tester.tap(find.text('Push Day'));
        await tester.pumpAndSettle();

        // Preview sheet is open
        expect(find.text('Start workout'), findsOneWidget);
      },
    );
  });
}
