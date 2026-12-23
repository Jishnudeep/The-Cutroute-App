import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/theme/colors.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/widgets/kinetic_button.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/screens/routine_editor_screen.dart';
import '../test_utils/wcag_contrast.dart';

class MockRoutineRepository extends Mock implements RoutineRepository {}

void main() {
  setUpAll(() {
    registerFallbackValue(const RoutineDraft(name: 'fallback'));
    registerFallbackValue(MuscleGroup.chest);
  });

  group('RoutineEditorScreen', () {
    late MockRoutineRepository mockRepo;

    setUp(() {
      mockRepo = MockRoutineRepository();
    });

    Widget createTestWidget() {
      return ProviderScope(
        overrides: [routineRepositoryProvider.overrideWithValue(mockRepo)],
        child: const MaterialApp(home: RoutineEditorScreen()),
      );
    }

    testWidgets('shows empty state with working "Add exercise" button', (
      tester,
    ) async {
      await tester.pumpWidget(createTestWidget());

      expect(find.text('No exercises added yet'), findsOneWidget);
      expect(find.text('Add Exercise'), findsOneWidget);
    });

    testWidgets('has one Save button and says what is missing', (tester) async {
      await tester.pumpWidget(createTestWidget());

      expect(find.text('Save'), findsNothing);
      expect(find.text('Save Routine'), findsOneWidget);
      expect(
        find.text('Add a name and at least one exercise to save.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'keeps a single "Add Exercise" button once exercises are added',
      (tester) async {
        when(() => mockRepo.searchExercises(any())).thenAnswer(
          (_) async => [
            const Exercise(
              id: 'ex-inc',
              name: 'Incline DB Press',
              muscleGroup: MuscleGroup.chest,
            ),
          ],
        );

        await tester.pumpWidget(createTestWidget());
        await tester.tap(find.text('Add Exercise'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Incline DB Press'));
        await tester.pumpAndSettle();

        expect(find.text('No exercises added yet'), findsNothing);
        expect(find.text('Incline DB Press'), findsOneWidget);
        expect(find.text('Add Exercise'), findsOneWidget);
      },
    );

    testWidgets('typing "incline" in picker lists catalog match', (
      tester,
    ) async {
      when(() => mockRepo.searchExercises('incline')).thenAnswer(
        (_) async => [
          const Exercise(
            id: 'ex-inc',
            name: 'Incline DB Press',
            muscleGroup: MuscleGroup.chest,
          ),
        ],
      );

      await tester.pumpWidget(createTestWidget());

      // Tap "Add Exercise"
      await tester.tap(find.text('Add Exercise').first);
      await tester.pumpAndSettle();

      // Enter search text
      await tester.enterText(find.byType(TextField).last, 'incline');
      await tester.pumpAndSettle();

      expect(find.text('Incline DB Press'), findsOneWidget);
    });

    testWidgets(
      'creating new exercise requires muscle group before confirm button enables',
      (tester) async {
        when(
          () => mockRepo.searchExercises('Dragon Flag'),
        ).thenAnswer((_) async => []);
        when(
          () => mockRepo.createExercise('Dragon Flag', MuscleGroup.abs),
        ).thenAnswer(
          (_) async => const Exercise(
            id: 'ex-df',
            name: 'Dragon Flag',
            muscleGroup: MuscleGroup.abs,
          ),
        );

        await tester.pumpWidget(createTestWidget());

        // Open picker
        await tester.tap(find.text('Add Exercise').first);
        await tester.pumpAndSettle();

        // Type unknown name
        await tester.enterText(find.byType(TextField).last, 'Dragon Flag');
        await tester.pumpAndSettle();

        // Look for "Create 'Dragon Flag'"
        expect(find.text("Create 'Dragon Flag'"), findsOneWidget);
        await tester.tap(find.text("Create 'Dragon Flag'"));
        await tester.pumpAndSettle();

        // Confirm button should be disabled initially
        final confirmBtnFinder = find.widgetWithText(ElevatedButton, 'Confirm');
        if (confirmBtnFinder.evaluate().isNotEmpty) {
          final btn = tester.widget<ElevatedButton>(confirmBtnFinder);
          expect(btn.onPressed, isNull);
        }

        // Select 'Abs' chip
        await tester.tap(find.text('Abs'));
        await tester.pumpAndSettle();

        // Now confirm button is enabled
        final enabledBtn = tester.widget<ElevatedButton>(confirmBtnFinder);
        expect(enabledBtn.onPressed, isNotNull);

        // Confirm creation
        await tester.tap(confirmBtnFinder);
        await tester.pumpAndSettle();

        // Verify exercise added to editor
        expect(find.text('Dragon Flag'), findsOneWidget);
      },
    );

    testWidgets(
      'failing search shows error state with 48 dp Try again button and retries',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        try {
          when(
            () => mockRepo.searchExercises(any()),
          ).thenThrow(const ApiException(500, 'Failed to load exercises'));

          await tester.pumpWidget(createTestWidget());
          await tester.tap(find.text('Add Exercise').first);
          await tester.pumpAndSettle();

          const serverMsg =
              'Something went wrong on our side. Please try again in a moment.';
          expect(find.text(serverMsg), findsOneWidget);
          final retryFinder = find.widgetWithText(ElevatedButton, 'Try again');
          expect(retryFinder, findsOneWidget);

          final retrySize = tester.getSize(retryFinder);
          expect(retrySize.width, greaterThanOrEqualTo(48));
          expect(retrySize.height, greaterThanOrEqualTo(48));
          expect(find.bySemanticsLabel('Try again'), findsOneWidget);
          expect(find.bySemanticsLabel(serverMsg), findsOneWidget);

          when(() => mockRepo.searchExercises(any())).thenAnswer(
            (_) async => [
              const Exercise(
                id: 'ex-row',
                name: 'Barbell Row',
                muscleGroup: MuscleGroup.back,
              ),
            ],
          );

          await tester.tap(retryFinder);
          await tester.pumpAndSettle();

          verify(() => mockRepo.searchExercises('')).called(2);
          expect(find.text(serverMsg), findsNothing);
          expect(retryFinder, findsNothing);
          expect(find.text('Barbell Row'), findsOneWidget);
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'successful search with zero matches shows normal empty state distinct from error state',
      (tester) async {
        when(() => mockRepo.searchExercises(any())).thenAnswer((_) async => []);

        await tester.pumpWidget(createTestWidget());
        await tester.tap(find.text('Add Exercise').first);
        await tester.pumpAndSettle();

        expect(find.text('No exercises found'), findsOneWidget);
        expect(find.text('Try again'), findsNothing);
        expect(find.text('Failed to load exercises'), findsNothing);

        await tester.enterText(find.byType(TextField).last, 'Dragon Flag');
        await tester.pumpAndSettle();

        expect(find.text("Create 'Dragon Flag'"), findsOneWidget);
        expect(find.text('Try again'), findsNothing);
        expect(find.text('Failed to load exercises'), findsNothing);
      },
    );

    testWidgets(
      'leaving create mode clears stale create error before re-entering',
      (tester) async {
        when(() => mockRepo.searchExercises(any())).thenAnswer((_) async => []);
        when(
          () => mockRepo.createExercise(any(), any()),
        ).thenThrow(const ApiException(500, 'Could not save exercise'));

        await tester.pumpWidget(createTestWidget());
        await tester.tap(find.text('Add Exercise').first);
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).last, 'Dragon Flag');
        await tester.pumpAndSettle();
        await tester.tap(find.text("Create 'Dragon Flag'"));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Abs'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Confirm'));
        await tester.pumpAndSettle();

        const serverMsg =
            'Something went wrong on our side. Please try again in a moment.';
        expect(find.text(serverMsg), findsOneWidget);

        await tester.tap(find.widgetWithText(TextButton, 'Back'));
        await tester.pumpAndSettle();

        await tester.tap(find.text("Create 'Dragon Flag'"));
        await tester.pumpAndSettle();

        expect(find.text(serverMsg), findsNothing);
      },
    );

    testWidgets(
      'disabled Save Routine shows readable reason above button and hides when valid',
      (tester) async {
        when(() => mockRepo.searchExercises(any())).thenAnswer(
          (_) async => [
            const Exercise(
              id: 'ex-1',
              name: 'Bench Press',
              muscleGroup: MuscleGroup.chest,
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [routineRepositoryProvider.overrideWithValue(mockRepo)],
            child: MaterialApp(
              theme: OrangeTheme.data,
              home: const RoutineEditorScreen(),
            ),
          ),
        );

        const bothMissing = 'Add a name and at least one exercise to save.';
        final reasonFinder = find.text(bothMissing);
        expect(reasonFinder, findsOneWidget);

        final reasonWidget = tester.widget<Text>(reasonFinder);
        expect(reasonWidget.style?.fontSize ?? 0, greaterThanOrEqualTo(14.0));
        expect(
          contrastRatio(reasonWidget.style!.color!, AppColors.background),
          greaterThanOrEqualTo(4.5),
        );

        final buttonFinder = find.byType(KineticButton);
        expect(
          tester.getBottomLeft(reasonFinder).dy,
          lessThanOrEqualTo(tester.getTopLeft(buttonFinder).dy),
        );
        expect(tester.widget<KineticButton>(buttonFinder).onPressed, isNull);

        // Fill name only -> missing exercise message
        await tester.enterText(find.byType(TextFormField).first, 'Push Day');
        await tester.pump();

        expect(find.text(bothMissing), findsNothing);
        expect(find.text('Add at least one exercise to save.'), findsOneWidget);
        expect(tester.widget<KineticButton>(buttonFinder).onPressed, isNull);

        // Add exercise -> reason hidden and Save Routine enabled
        await tester.tap(find.text('Add Exercise'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bench Press'));
        await tester.pumpAndSettle();

        expect(find.text('Add at least one exercise to save.'), findsNothing);
        expect(find.text('Add a routine name to save.'), findsNothing);
        expect(tester.widget<KineticButton>(buttonFinder).onPressed, isNotNull);

        // Clear name while keeping exercise -> missing name message
        await tester.enterText(find.byType(TextFormField).first, '');
        await tester.pump();
        expect(find.text('Add a routine name to save.'), findsOneWidget);
        expect(tester.widget<KineticButton>(buttonFinder).onPressed, isNull);

        // Re-enter name -> reason hidden and Save Routine enabled again
        await tester.enterText(find.byType(TextFormField).first, 'Push Day');
        await tester.pump();
        expect(find.text('Add a routine name to save.'), findsNothing);
        expect(tester.widget<KineticButton>(buttonFinder).onPressed, isNotNull);
      },
    );
  });
}
