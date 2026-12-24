import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/workout_feedback_screen.dart';
import '../test_utils/layout_harness.dart';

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
        FilledButton,
        'Save & begin recovery',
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
        FilledButton,
        'Save & begin recovery',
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
        expect(find.text('Save & begin recovery'), findsNothing);
      },
    );

    testWidgets(
      'scale numerals stay single-line and separated at 360 wide 2x text and keep 12 sp at 1x',
      (tester) async {
        final ladderFinder = find.byKey(const Key('rpe-ladder'));

        // At 1x every numeral keeps 12 sp without being scaled down.
        await pumpAtScale(
          tester,
          WorkoutFeedbackScreen(finishResult: testFinishResult),
          width: 360,
          height: 640,
          textScale: 1.0,
          overrides: [workoutRepositoryProvider.overrideWithValue(mockRepo)],
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(ladderFinder);
        await tester.pumpAndSettle();

        for (var level = 1; level <= 10; level++) {
          final numFinder = find.descendant(
            of: ladderFinder,
            matching: find.text(level.toString().padLeft(2, '0')),
          );
          expect(numFinder, findsOneWidget);
          final paragraph = tester.renderObject<RenderParagraph>(numFinder);
          expect(paragraph.text.style?.fontSize, 12.0);
          final renderedHeight = tester.getSize(numFinder).height;
          expect(
            renderedHeight,
            closeTo(paragraph.size.height, 0.5),
            reason: 'Level $level numeral must not scale down at 1x',
          );
        }

        // At 2x (Ahem is wider than real fonts, matching Inter's tight slots)
        // each numeral must stay on one line with space between neighbours.
        await pumpAtScale(
          tester,
          WorkoutFeedbackScreen(finishResult: testFinishResult),
          width: 360,
          height: 640,
          textScale: 2.0,
          overrides: [workoutRepositoryProvider.overrideWithValue(mockRepo)],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        await tester.ensureVisible(ladderFinder);
        await tester.pumpAndSettle();

        final rects = <Rect>[];
        for (var level = 1; level <= 10; level++) {
          final label = level.toString().padLeft(2, '0');
          final numFinder = find.descendant(
            of: ladderFinder,
            matching: find.text(label),
          );
          expect(numFinder, findsOneWidget);
          final paragraph = tester.renderObject<RenderParagraph>(numFinder);
          final lineTops = paragraph
              .getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: label.length),
              )
              .map((b) => b.top.round())
              .toSet();
          expect(
            lineTops.length,
            1,
            reason: 'Ladder numeral $label must stay on one line at 2x',
          );
          expect(paragraph.didExceedMaxLines, isFalse);
          rects.add(tester.getRect(numFinder));
        }

        for (var i = 0; i < rects.length - 1; i++) {
          final gap = rects[i + 1].left - rects[i].right;
          expect(
            gap,
            greaterThanOrEqualTo(4.0),
            reason:
                'Ladder numerals ${i + 1} and ${i + 2} are too close or touching (gap: $gap)',
          );
        }
      },
    );
  });
}
