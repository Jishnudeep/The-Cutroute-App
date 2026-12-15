import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/workout_feedback_screen.dart';

class MockWorkoutRepository extends Mock implements WorkoutRepository {}

void main() {
  group('WorkoutFeedbackScreen', () {
    late MockWorkoutRepository mockRepo;

    final testFinishResult = FinishResult(
      session: WorkoutSession(
        id: 'sess-fb-1',
        startTime: DateTime.now().subtract(const Duration(minutes: 42)),
        status: 'completed',
        localDate: '2026-10-23',
      ),
      setsLogged: 7,
      durationMinutes: 42,
      muscleGroups: const [
        MuscleGroup.chest,
        MuscleGroup.shoulders,
        MuscleGroup.triceps,
      ],
    );

    setUp(() {
      mockRepo = MockWorkoutRepository();
    });

    testWidgets('shows durationMinutes, setsLogged, and lists muscle labels', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [workoutRepositoryProvider.overrideWithValue(mockRepo)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: WorkoutFeedbackScreen(finishResult: testFinishResult),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('42'), findsOneWidget);
      expect(find.text('Chest'), findsOneWidget);
      expect(find.text('Shoulders'), findsOneWidget);
      expect(find.text('Triceps'), findsOneWidget);
      // Both setsLogged and RPE default to 7, so at least 1 widget with text '7'
      expect(find.text('7'), findsAtLeastNWidgets(1));
    });

    testWidgets('Save sends rpe and note once, second tap does nothing', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(() => tester.view.resetPhysicalSize());

      final completer = Completer<void>();
      when(
        () => mockRepo.submitFeedback(any(), any(), any()),
      ).thenAnswer((_) => completer.future);

      final container = ProviderContainer(
        overrides: [workoutRepositoryProvider.overrideWithValue(mockRepo)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: WorkoutFeedbackScreen(finishResult: testFinishResult),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final saveButton = find.widgetWithText(
        ElevatedButton,
        'Save & Begin Recovery',
      );
      expect(saveButton, findsOneWidget);
      await tester.ensureVisible(saveButton);

      await tester.tap(saveButton);
      await tester.tap(saveButton); // Second tap while saving
      completer.complete();
      await tester.pumpAndSettle();

      verify(
        () => mockRepo.submitFeedback('sess-fb-1', any(), any()),
      ).called(1);
    });

    testWidgets('shows "Rating already saved." on 409 error', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(() => tester.view.resetPhysicalSize());

      when(
        () => mockRepo.submitFeedback(any(), any(), any()),
      ).thenThrow(const ApiException(409, 'Rating already submitted'));

      final container = ProviderContainer(
        overrides: [workoutRepositoryProvider.overrideWithValue(mockRepo)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: WorkoutFeedbackScreen(finishResult: testFinishResult),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final saveButton = find.widgetWithText(
        ElevatedButton,
        'Save & Begin Recovery',
      );
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('Rating already saved.'), findsOneWidget);
    });

    testWidgets('has no separate close button next to "Skip feedback"', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [workoutRepositoryProvider.overrideWithValue(mockRepo)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: WorkoutFeedbackScreen(finishResult: testFinishResult),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.text('Skip feedback'), findsOneWidget);
    });

    testWidgets('Skip sends nothing', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [workoutRepositoryProvider.overrideWithValue(mockRepo)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: WorkoutFeedbackScreen(finishResult: testFinishResult),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final skipButton = find.text('Skip feedback');
      expect(skipButton, findsOneWidget);
      await tester.ensureVisible(skipButton);
      await tester.tap(skipButton);
      await tester.pumpAndSettle();

      verifyNever(() => mockRepo.submitFeedback(any(), any(), any()));
    });

    testWidgets(
      'finishing with zero sets shows "No sets logged" and offers Discard instead of rating',
      (tester) async {
        final zeroFinishResult = FinishResult(
          session: WorkoutSession(
            id: 'sess-empty',
            startTime: DateTime.now().subtract(const Duration(minutes: 5)),
            status: 'completed',
            localDate: '2026-10-23',
          ),
          setsLogged: 0,
          durationMinutes: 5,
          muscleGroups: const [],
        );

        final container = ProviderContainer(
          overrides: [workoutRepositoryProvider.overrideWithValue(mockRepo)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: WorkoutFeedbackScreen(finishResult: zeroFinishResult),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('No sets logged'), findsOneWidget);
        expect(find.text('Discard workout'), findsOneWidget);
        expect(find.text('Save & Begin Recovery'), findsNothing);
      },
    );
  });
}
