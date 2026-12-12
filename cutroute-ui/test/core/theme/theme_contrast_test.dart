import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/theme/colors.dart';
import 'package:cutroute/core/theme/theme.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/goal_details_screen.dart';
import 'package:cutroute/screens/routine_editor_screen.dart';
import 'package:cutroute/screens/workout_feedback_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_utils/fake_profile_repository.dart';
import '../../test_utils/wcag_contrast.dart';

class _MockRoutineRepository extends Mock implements RoutineRepository {}

class _MockWorkoutRepository extends Mock implements WorkoutRepository {}

void main() {
  Color? readRenderedHintColor(WidgetTester tester, String hintText) {
    final hintTextFinder = find.text(hintText);
    expect(hintTextFinder, findsOneWidget);
    final textWidget = tester.widget<Text>(hintTextFinder);
    if (textWidget.style?.color != null) {
      return textWidget.style!.color;
    }
    final element = hintTextFinder.evaluate().single;
    return DefaultTextStyle.of(element).style.color;
  }

  InputDecorator readInputDecoratorForHint(
    WidgetTester tester,
    String hintText,
  ) {
    final hintTextFinder = find.text(hintText);
    final decoratorFinder = find.ancestor(
      of: hintTextFinder,
      matching: find.byType(InputDecorator),
    );
    expect(decoratorFinder, findsOneWidget);
    return tester.widget<InputDecorator>(decoratorFinder);
  }

  group('Theme InputDecoration contrast', () {
    test('theme inputDecorationTheme hintStyle and border meet WCAG', () {
      final inputTheme = AppTheme.darkTheme.inputDecorationTheme;
      final hintColor = inputTheme.hintStyle?.color;
      final fillColor = inputTheme.fillColor;
      expect(hintColor, isNotNull);
      expect(fillColor, isNotNull);
      expect(contrastRatio(hintColor!, fillColor!), greaterThanOrEqualTo(4.5));

      final labelColor = inputTheme.labelStyle?.color;
      if (labelColor != null) {
        expect(contrastRatio(labelColor, fillColor), greaterThanOrEqualTo(4.5));
      }
      final floatingColor = inputTheme.floatingLabelStyle?.color;
      if (floatingColor != null) {
        expect(
          contrastRatio(floatingColor, AppColors.background),
          greaterThanOrEqualTo(4.5),
        );
      }
      final helperColor = inputTheme.helperStyle?.color;
      if (helperColor != null) {
        expect(
          contrastRatio(helperColor, AppColors.background),
          greaterThanOrEqualTo(4.5),
        );
      }

      final enabledBorder = inputTheme.enabledBorder;
      expect(enabledBorder, isA<OutlineInputBorder>());
      final side = (enabledBorder! as OutlineInputBorder).borderSide;
      expect(side.style, equals(BorderStyle.solid));
      expect(side.width, greaterThanOrEqualTo(1.0));
      expect(
        contrastRatio(side.color, AppColors.background),
        greaterThanOrEqualTo(3.0),
      );
      expect(
        contrastRatio(side.color, AppColors.surfaceContainerHigh),
        greaterThanOrEqualTo(3.0),
      );
    });

    testWidgets(
      'rendered TextField reads effective hint color and visible enabled border from ThemeData',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(16),
                child: TextField(
                  decoration: InputDecoration(hintText: 'you@example.com'),
                ),
              ),
            ),
          ),
        );

        final hintColor = readRenderedHintColor(tester, 'you@example.com');
        final decorator = readInputDecoratorForHint(tester, 'you@example.com');
        final effectiveFill =
            decorator.decoration.fillColor ??
            AppTheme.darkTheme.inputDecorationTheme.fillColor!;
        expect(hintColor, isNotNull);
        expect(
          contrastRatio(hintColor!, effectiveFill),
          greaterThanOrEqualTo(4.5),
        );

        final enabledBorder =
            decorator.decoration.enabledBorder ??
            AppTheme.darkTheme.inputDecorationTheme.enabledBorder;
        expect(enabledBorder, isA<OutlineInputBorder>());
        final side = (enabledBorder! as OutlineInputBorder).borderSide;
        expect(side.style, equals(BorderStyle.solid));
        expect(
          contrastRatio(side.color, AppColors.background),
          greaterThanOrEqualTo(3.0),
        );
      },
    );

    testWidgets(
      'WorkoutFeedbackScreen notes field has >=4.5:1 hint and >=3.0:1 enabled border',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.5;
        addTearDown(() => tester.view.resetPhysicalSize());

        final mockWorkoutRepo = _MockWorkoutRepository();
        final finishResult = FinishResult(
          session: WorkoutSession(
            id: 's1',
            startTime: DateTime.now().subtract(const Duration(minutes: 30)),
            status: 'completed',
            localDate: '2026-12-12',
          ),
          setsLogged: 3,
          durationMinutes: 30,
          muscleGroups: const [MuscleGroup.chest],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: WorkoutFeedbackScreen(finishResult: finishResult),
            ),
          ),
        );
        await tester.pumpAndSettle();

        const hint = 'What felt off? What clicked?';
        final hintColor = readRenderedHintColor(tester, hint);
        final decorator = readInputDecoratorForHint(tester, hint);
        final fill =
            decorator.decoration.fillColor ??
            AppTheme.darkTheme.inputDecorationTheme.fillColor!;
        final effectiveBg = fill == Colors.transparent
            ? AppColors.background
            : fill;

        expect(
          contrastRatio(hintColor!, effectiveBg),
          greaterThanOrEqualTo(4.5),
        );

        final border =
            decorator.decoration.enabledBorder ??
            AppTheme.darkTheme.inputDecorationTheme.enabledBorder;
        expect(border, isNotNull);
        expect(border!.borderSide.style, equals(BorderStyle.solid));
        expect(
          contrastRatio(border.borderSide.color, AppColors.background),
          greaterThanOrEqualTo(3.0),
        );
      },
    );

    testWidgets(
      'GoalDetailsScreen target-weight field has >=4.5:1 hint and visible border',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              profileRepositoryProvider.overrideWithValue(
                FakeProfileRepository(),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const GoalDetailsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        const hint = 'For example 70';
        final hintColor = readRenderedHintColor(tester, hint);
        final decorator = readInputDecoratorForHint(tester, hint);
        final fill =
            decorator.decoration.fillColor ??
            AppTheme.darkTheme.inputDecorationTheme.fillColor!;
        expect(contrastRatio(hintColor!, fill), greaterThanOrEqualTo(4.5));

        final border =
            decorator.decoration.enabledBorder ??
            AppTheme.darkTheme.inputDecorationTheme.enabledBorder;
        expect(border, isNotNull);
        expect(border!.borderSide.style, equals(BorderStyle.solid));
        // The field now sits straight on the screen background.
        expect(
          contrastRatio(border.borderSide.color, AppColors.background),
          greaterThanOrEqualTo(3.0),
        );
      },
    );

    testWidgets(
      'RoutineEditorScreen picker search field, target fields, and selected chip meet contrast',
      (tester) async {
        final mockRoutineRepo = _MockRoutineRepository();
        when(() => mockRoutineRepo.searchExercises(any())).thenAnswer(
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
            overrides: [
              routineRepositoryProvider.overrideWithValue(mockRoutineRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const RoutineEditorScreen(),
            ),
          ),
        );

        // Open exercise picker and check search field
        await tester.tap(find.text('Add Exercise'));
        await tester.pumpAndSettle();

        const searchHint = 'Search or type exercise name...';
        final searchHintColor = readRenderedHintColor(tester, searchHint);
        final searchDecorator = readInputDecoratorForHint(tester, searchHint);
        final searchFill =
            searchDecorator.decoration.fillColor ??
            AppTheme.darkTheme.inputDecorationTheme.fillColor!;
        expect(
          contrastRatio(searchHintColor!, searchFill),
          greaterThanOrEqualTo(4.5),
        );
        final searchBorder =
            searchDecorator.decoration.enabledBorder ??
            AppTheme.darkTheme.inputDecorationTheme.enabledBorder;
        expect(searchBorder!.borderSide.style, equals(BorderStyle.solid));
        expect(
          contrastRatio(
            searchBorder.borderSide.color,
            AppColors.surfaceContainerLow,
          ),
          greaterThanOrEqualTo(3.0),
        );

        // Enter custom exercise name and check selected ChoiceChip contrast
        when(
          () => mockRoutineRepo.searchExercises('Dragon Flag'),
        ).thenAnswer((_) async => []);
        await tester.enterText(find.byType(TextField).last, 'Dragon Flag');
        await tester.pumpAndSettle();
        await tester.tap(find.text("Create 'Dragon Flag'"));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Abs'));
        await tester.pumpAndSettle();

        final absChip = tester.widget<ChoiceChip>(
          find.widgetWithText(ChoiceChip, 'Abs'),
        );
        expect(absChip.selected, isTrue);
        final selectedChipBg = absChip.selectedColor!;
        final absText = tester.widget<Text>(find.text('Abs'));
        final absColor =
            absChip.labelStyle?.color ??
            absText.style?.color ??
            DefaultTextStyle.of(
              find.text('Abs').evaluate().single,
            ).style.color!;
        expect(
          contrastRatio(absColor, selectedChipBg),
          greaterThanOrEqualTo(4.5),
        );

        // Return and pick Bench Press to verify _NumberField enabled border
        await tester.tap(find.widgetWithText(TextButton, 'Back'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'Bench');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bench Press'));
        await tester.pumpAndSettle();

        final setsDecorator = tester.widget<InputDecorator>(
          find.ancestor(
            of: find.text('3'),
            matching: find.byType(InputDecorator),
          ),
        );
        final setsBorder =
            setsDecorator.decoration.enabledBorder ??
            AppTheme.darkTheme.inputDecorationTheme.enabledBorder;
        expect(setsBorder!.borderSide.style, equals(BorderStyle.solid));
        expect(
          contrastRatio(
            setsBorder.borderSide.color,
            AppColors.surfaceContainerHigh,
          ),
          greaterThanOrEqualTo(3.0),
        );
      },
    );
  });
}
