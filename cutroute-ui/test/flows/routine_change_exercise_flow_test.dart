import 'dart:ui' show Tristate;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/widgets/kinetic_button.dart';
import 'package:cutroute/core/widgets/kinetic_card.dart';
import 'package:cutroute/main.dart';
import 'package:cutroute/screens/routine_editor_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/fake_backend.dart';
import '../test_utils/layout_harness.dart';
import '../test_utils/wcag_contrast.dart';

Map<String, dynamic> _twoExerciseRoutine({
  String id = 'r-1',
  String name = 'Push A',
  String firstExerciseId = 'ex-bench',
  String firstName = 'Bench Press',
  String firstMuscle = 'chest',
}) => {
  'id': id,
  'name': name,
  'notes': 'Warm up',
  'exercises': [
    {
      'id': 're-1',
      'exercise_id': firstExerciseId,
      'name': firstName,
      'muscle_group': firstMuscle,
      'sort_order': 1,
      'target_sets': 4,
      'target_reps_min': 6,
      'target_reps_max': 8,
      'start_weight_kg': 62.5,
    },
    {
      'id': 're-2',
      'exercise_id': 'ex-squat',
      'name': 'Squat',
      'muscle_group': 'quads',
      'sort_order': 2,
      'target_sets': 3,
      'target_reps_min': 8,
      'target_reps_max': 12,
      'start_weight_kg': 100.0,
    },
  ],
};

void main() {
  late FakeBackend backend;
  late ProviderContainer container;
  late List<String> recordedRequests;

  Future<void> pumpRealApp(
    WidgetTester tester, {
    List<Map<String, dynamic>>? routines,
    List<Map<String, dynamic>>? extraExercises,
    Size size = const Size(800, 1600),
    double textScale = 1.0,
  }) async {
    recordedRequests = [];
    backend = FakeBackend([
      FakeUser(
        email: 'a@example.com',
        accessToken: 'tok-a',
        routines: routines ?? [_twoExerciseRoutine()],
      ),
    ]);
    if (extraExercises != null) {
      backend.exercises.addAll(extraExercises);
    }

    container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(
          InMemoryTokenStore(const Tokens(access: 'tok-a', refresh: 'ref-a')),
        ),
        timezoneProvider.overrideWithValue(() async => 'UTC'),
      ],
    );
    addTearDown(container.dispose);
    final dio = container.read(apiClientProvider).dio;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          recordedRequests.add('${options.method} ${options.path}');
          handler.next(options);
        },
      ),
    );
    dio.httpClientAdapter = backend;

    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const CutRouteApp(),
      ),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go('/workouts');
    await tester.pumpAndSettle();
    expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
  }

  Future<void> openEditRoutine(WidgetTester tester, String name) async {
    final routineFinder = find.text(name);
    await tester.ensureVisible(routineFinder);
    await tester.pumpAndSettle();
    await tester.tap(routineFinder);
    await tester.pumpAndSettle();
    final editFinder = find.text('Edit');
    await tester.ensureVisible(editFinder);
    await tester.pumpAndSettle();
    await tester.tap(editFinder);
    await tester.pumpAndSettle();
    expect(find.byType(RoutineEditorScreen), findsOneWidget);
  }

  Finder changeButtonFor(String exerciseName) =>
      find.byTooltip('Change $exerciseName');

  /// Number fields: routine name = 0, notes = 1, then 4 fields per card.
  Finder cardNumberField(int cardIndex, int fieldIndex) =>
      find.byType(TextFormField).at(2 + cardIndex * 4 + fieldIndex);

  String textOf(WidgetTester tester, Finder field) => tester
      .widget<EditableText>(
        find.descendant(of: field, matching: find.byType(EditableText)),
      )
      .controller
      .text;

  group('Change exercise flow', () {
    testWidgets(
      'changes one exercise, keeps other card and all numbers, saves PUT without renaming catalogue, reopens with new exercise',
      (tester) async {
        await pumpRealApp(
          tester,
          extraExercises: [
            {
              'id': 'ex-incline',
              'name': 'Incline Dumbbell Press',
              'muscle_group': 'chest',
            },
          ],
        );
        await openEditRoutine(tester, 'Push A');

        expect(find.text('Bench Press'), findsOneWidget);
        expect(find.text('Squat'), findsOneWidget);
        expect(find.byIcon(Icons.swap_horiz), findsNWidgets(2));

        await tester.tap(changeButtonFor('Bench Press'));
        await tester.pumpAndSettle();

        expect(find.text('Change exercise'), findsOneWidget);
        await tester.tap(find.text('Incline Dumbbell Press'));
        await tester.pumpAndSettle();

        expect(find.text('Incline Dumbbell Press'), findsOneWidget);
        expect(find.text('Bench Press'), findsNothing);
        expect(find.text('Squat'), findsOneWidget);
        expect(find.text('Changed to Incline Dumbbell Press'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);

        // Card 0 numbers untouched.
        expect(textOf(tester, cardNumberField(0, 0)), '4');
        expect(textOf(tester, cardNumberField(0, 1)), '6');
        expect(textOf(tester, cardNumberField(0, 2)), '8');
        expect(textOf(tester, cardNumberField(0, 3)), '62.5');
        // Card 1 numbers untouched.
        expect(textOf(tester, cardNumberField(1, 0)), '3');
        expect(textOf(tester, cardNumberField(1, 1)), '8');
        expect(textOf(tester, cardNumberField(1, 2)), '12');
        expect(textOf(tester, cardNumberField(1, 3)), '100.0');

        await tester.tap(find.text('Save routine'));
        await tester.pumpAndSettle();

        expect(backend.updateBodies, hasLength(1));
        final exercises = backend.updateBodies.single['exercises'] as List;
        expect(exercises, hasLength(2));
        expect(exercises[0], {
          'exercise_id': 'ex-incline',
          'sort_order': 1,
          'target_sets': 4,
          'target_reps_min': 6,
          'target_reps_max': 8,
          'start_weight_kg': 62.5,
        });
        expect(exercises[1], {
          'exercise_id': 'ex-squat',
          'sort_order': 2,
          'target_sets': 3,
          'target_reps_min': 8,
          'target_reps_max': 12,
          'start_weight_kg': 100.0,
        });

        // No rename/edit/delete request ever sent to /api/exercises.
        final catalogueMutations = recordedRequests.where(
          (r) =>
              r.contains('/api/exercises') &&
              !r.startsWith('GET ') &&
              !r.startsWith('POST /api/exercises'),
        );
        expect(catalogueMutations, isEmpty);
        expect(backend.exerciseCreateBodies, isEmpty);

        // Reopen Edit and confirm the new exercise is shown.
        await openEditRoutine(tester, 'Push A');
        expect(find.text('Incline Dumbbell Press'), findsOneWidget);
        expect(find.text('Bench Press'), findsNothing);
      },
    );

    testWidgets(
      'Undo restores old exercise and leaves clean; without Undo Back asks Discard changes?',
      (tester) async {
        await pumpRealApp(
          tester,
          extraExercises: [
            {
              'id': 'ex-incline',
              'name': 'Incline Dumbbell Press',
              'muscle_group': 'chest',
            },
          ],
        );
        await openEditRoutine(tester, 'Push A');

        await tester.tap(changeButtonFor('Bench Press'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Incline Dumbbell Press'));
        await tester.pumpAndSettle();

        // Verify snackbar auto-dismiss config (duration 6s, persist false).
        final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
        expect(snackBar.duration, const Duration(seconds: 6));
        expect(snackBar.persist, isFalse);

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();

        expect(find.text('Bench Press'), findsOneWidget);
        expect(find.text('Incline Dumbbell Press'), findsNothing);

        // Back leaves without asking.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Discard changes?'), findsNothing);
        expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);

        // Reopen, change without Undo, and Back asks Discard changes?.
        await openEditRoutine(tester, 'Push A');
        await tester.tap(changeButtonFor('Bench Press'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Incline Dumbbell Press'));
        await tester.pumpAndSettle();

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Discard changes?'), findsOneWidget);
      },
    );

    testWidgets(
      'snack bar dismisses after 6 seconds so it does not sit over Save',
      (tester) async {
        await pumpRealApp(
          tester,
          extraExercises: [
            {
              'id': 'ex-incline',
              'name': 'Incline Dumbbell Press',
              'muscle_group': 'chest',
            },
          ],
        );
        await openEditRoutine(tester, 'Push A');

        await tester.tap(changeButtonFor('Bench Press'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Incline Dumbbell Press'));
        await tester.pumpAndSettle();
        expect(find.text('Changed to Incline Dumbbell Press'), findsOneWidget);

        await tester.pump(const Duration(seconds: 7));
        await tester.pumpAndSettle();
        expect(find.text('Changed to Incline Dumbbell Press'), findsNothing);
      },
    );

    testWidgets('invalid number and typed 60. survive change and Undo', (
      tester,
    ) async {
      await pumpRealApp(
        tester,
        extraExercises: [
          {
            'id': 'ex-incline',
            'name': 'Incline Dumbbell Press',
            'muscle_group': 'chest',
          },
        ],
      );
      await openEditRoutine(tester, 'Push A');

      await tester.enterText(cardNumberField(0, 0), '25');
      await tester.enterText(cardNumberField(0, 3), '60.');
      await tester.pump();
      expect(find.text('Use 1 to 20 sets.'), findsOneWidget);
      expect(textOf(tester, cardNumberField(0, 3)), '60.');
      expect(
        tester.widget<KineticButton>(find.byType(KineticButton)).onPressed,
        isNull,
      );

      // Change exercise.
      await tester.tap(changeButtonFor('Bench Press'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Incline Dumbbell Press'));
      await tester.pumpAndSettle();

      expect(textOf(tester, cardNumberField(0, 0)), '25');
      expect(find.text('Use 1 to 20 sets.'), findsOneWidget);
      expect(textOf(tester, cardNumberField(0, 3)), '60.');
      expect(
        tester.widget<KineticButton>(find.byType(KineticButton)).onPressed,
        isNull,
      );

      // Undo keeps both the invalid number and '60.'.
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(find.text('Bench Press'), findsOneWidget);
      expect(textOf(tester, cardNumberField(0, 0)), '25');
      expect(find.text('Use 1 to 20 sets.'), findsOneWidget);
      expect(textOf(tester, cardNumberField(0, 3)), '60.');
    });

    testWidgets('Undo after reorder acts on the right card', (tester) async {
      await pumpRealApp(
        tester,
        extraExercises: [
          {
            'id': 'ex-incline',
            'name': 'Incline Dumbbell Press',
            'muscle_group': 'chest',
          },
        ],
      );
      await openEditRoutine(tester, 'Push A');

      await tester.tap(changeButtonFor('Bench Press'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Incline Dumbbell Press'));
      await tester.pumpAndSettle();

      // Drag the real reorder handle of card 0 down past card 1.
      final firstHandle = find.byType(ReorderableDragStartListener).first;
      final secondCardBottom = tester.getBottomLeft(
        find.byType(KineticCard).last,
      );
      final start = tester.getCenter(firstHandle);
      final totalDeltaY = secondCardBottom.dy - start.dy + 40;
      final gesture = await tester.startGesture(start);
      await tester.pump();
      const steps = 10;
      for (var i = 1; i <= steps; i++) {
        await gesture.moveBy(Offset(0, totalDeltaY / steps));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.text('1.'), findsOneWidget);
      expect(textOf(tester, cardNumberField(0, 0)), '3'); // Squat moved up
      expect(textOf(tester, cardNumberField(1, 0)), '4'); // Incline moved down

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      // Squat stays card 0, Bench Press is restored on card 1 with sets=4.
      expect(find.text('Squat'), findsOneWidget);
      expect(find.text('Bench Press'), findsOneWidget);
      expect(textOf(tester, cardNumberField(0, 0)), '3');
      expect(textOf(tester, cardNumberField(1, 0)), '4');
    });

    testWidgets('Undo after removing the changed card does nothing', (
      tester,
    ) async {
      await pumpRealApp(
        tester,
        extraExercises: [
          {
            'id': 'ex-incline',
            'name': 'Incline Dumbbell Press',
            'muscle_group': 'chest',
          },
        ],
      );
      await openEditRoutine(tester, 'Push A');

      await tester.tap(changeButtonFor('Bench Press'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Incline Dumbbell Press'));
      await tester.pumpAndSettle();

      // Capture the Undo action callback before removing replaces the snack bar.
      final changeSnackBar = tester.widget<SnackBar>(find.byType(SnackBar));
      final undoCallback = changeSnackBar.action!.onPressed;

      await tester.tap(find.byTooltip('Remove exercise').first);
      await tester.pumpAndSettle();
      expect(find.text('Incline Dumbbell Press'), findsNothing);
      expect(find.text('Squat'), findsOneWidget);

      undoCallback();
      await tester.pumpAndSettle();
      expect(find.text('Bench Press'), findsNothing);
      expect(find.text('Squat'), findsOneWidget);
    });

    testWidgets(
      'Undo when old exercise was added again changes nothing and explains why',
      (tester) async {
        await pumpRealApp(
          tester,
          extraExercises: [
            {
              'id': 'ex-incline',
              'name': 'Incline Dumbbell Press',
              'muscle_group': 'chest',
            },
          ],
        );
        await openEditRoutine(tester, 'Push A');

        await tester.tap(changeButtonFor('Bench Press'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Incline Dumbbell Press'));
        await tester.pumpAndSettle();

        // Capture Undo action before Add exercise opens the sheet.
        final changeSnackBar = tester.widget<SnackBar>(find.byType(SnackBar));
        final undoCallback = changeSnackBar.action!.onPressed;

        await tester.tap(find.text('Add exercise'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bench Press'));
        await tester.pumpAndSettle();

        undoCallback();
        await tester.pumpAndSettle();

        expect(
          find.text('Bench Press is already in this routine'),
          findsOneWidget,
        );
        expect(find.text('Incline Dumbbell Press'), findsOneWidget);
        expect(find.text('Bench Press'), findsOneWidget);
      },
    );

    testWidgets('leaving editor via Discard closes the change snack bar', (
      tester,
    ) async {
      await pumpRealApp(
        tester,
        extraExercises: [
          {
            'id': 'ex-incline',
            'name': 'Incline Dumbbell Press',
            'muscle_group': 'chest',
          },
        ],
      );
      await openEditRoutine(tester, 'Push A');

      await tester.tap(changeButtonFor('Bench Press'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Incline Dumbbell Press'));
      await tester.pumpAndSettle();
      final discardUndo = tester
          .widget<SnackBar>(find.byType(SnackBar))
          .action!
          .onPressed;

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
      expect(find.text('Undo'), findsNothing);

      discardUndo();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await openEditRoutine(tester, 'Push A');
      expect(find.text('Bench Press'), findsOneWidget);
    });

    testWidgets('leaving editor via Save closes the change snack bar', (
      tester,
    ) async {
      await pumpRealApp(
        tester,
        extraExercises: [
          {
            'id': 'ex-incline',
            'name': 'Incline Dumbbell Press',
            'muscle_group': 'chest',
          },
        ],
      );
      await openEditRoutine(tester, 'Push A');

      await tester.tap(changeButtonFor('Bench Press'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Incline Dumbbell Press'));
      await tester.pumpAndSettle();
      final saveUndo = tester
          .widget<SnackBar>(find.byType(SnackBar))
          .action!
          .onPressed;

      await tester.tap(find.text('Save routine'));
      await tester.pumpAndSettle();
      expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
      expect(find.text('Undo'), findsNothing);

      saveUndo();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await openEditRoutine(tester, 'Push A');
      expect(find.text('Incline Dumbbell Press'), findsOneWidget);
    });

    testWidgets(
      'leaving editor via plain Back on a clean draft closes the change snack bar',
      (tester) async {
        await pumpRealApp(
          tester,
          extraExercises: [
            {
              'id': 'ex-incline',
              'name': 'Incline Dumbbell Press',
              'muscle_group': 'chest',
            },
          ],
        );
        await openEditRoutine(tester, 'Push A');

        await tester.tap(changeButtonFor('Bench Press'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Incline Dumbbell Press'));
        await tester.pumpAndSettle();

        // Change back through the sheet so the draft is clean again.
        await tester.tap(changeButtonFor('Incline Dumbbell Press'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bench Press'));
        await tester.pumpAndSettle();
        expect(find.text('Changed to Bench Press'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Discard changes?'), findsNothing);
        expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
        expect(find.text('Undo'), findsNothing);
      },
    );

    testWidgets(
      'change sheet disables existing exercises with readable reason, supports search',
      (tester) async {
        await pumpRealApp(
          tester,
          extraExercises: [
            {
              'id': 'ex-incline',
              'name': 'Incline Dumbbell Press',
              'muscle_group': 'chest',
            },
          ],
        );
        await openEditRoutine(tester, 'Push A');

        await tester.tap(changeButtonFor('Bench Press'));
        await tester.pumpAndSettle();

        expect(find.text('Change exercise'), findsOneWidget);
        expect(find.text('Already in this routine'), findsNWidgets(2));

        // Disabled row semantics and contrast >= 4.5:1 against OrangeColors.card.
        final benchTile = find.ancestor(
          of: find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('Bench Press'),
          ),
          matching: find.byType(ListTile),
        );
        expect(tester.widget<ListTile>(benchTile).enabled, isFalse);

        final benchSemantics = tester.getSemantics(benchTile);
        expect(benchSemantics.flagsCollection.isEnabled, Tristate.isFalse);

        TextStyle resolvedStyleOf(Finder textFinder) {
          final element = tester.element(textFinder);
          final text = tester.widget<Text>(textFinder);
          return DefaultTextStyle.of(element).style.merge(text.style);
        }

        final benchTextStyle = resolvedStyleOf(
          find.descendant(of: benchTile, matching: find.text('Bench Press')),
        );
        final reasonTextStyle = resolvedStyleOf(
          find.descendant(
            of: benchTile,
            matching: find.text('Already in this routine'),
          ),
        );
        final enabledTile = find.ancestor(
          of: find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('Incline Dumbbell Press'),
          ),
          matching: find.byType(ListTile),
        );
        final enabledTitleStyle = resolvedStyleOf(
          find.descendant(
            of: enabledTile,
            matching: find.text('Incline Dumbbell Press'),
          ),
        );
        expect(benchTextStyle.fontSize, enabledTitleStyle.fontSize);
        expect(benchTextStyle.fontWeight, enabledTitleStyle.fontWeight);
        expect(benchTextStyle.color, OrangeColors.textSecondary);
        expect(
          contrastRatio(benchTextStyle.color!, OrangeColors.card),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrastRatio(reasonTextStyle.color!, OrangeColors.card),
          greaterThanOrEqualTo(4.5),
        );

        // Tapping a disabled row does nothing (sheet remains open).
        await tester.tap(benchTile);
        await tester.pumpAndSettle();
        expect(find.text('Change exercise'), findsOneWidget);

        // Search filters results and keeps disabled state on existing exercises.
        await tester.enterText(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(TextField),
          ),
          'incline',
        );
        await tester.pumpAndSettle();
        expect(find.text('Incline Dumbbell Press'), findsOneWidget);
        expect(find.text('Already in this routine'), findsNothing);
      },
    );

    testWidgets(
      'change sheet custom exercise: new one replaces, server-deduped duplicate is refused',
      (tester) async {
        await pumpRealApp(tester);
        await openEditRoutine(tester, 'Push A');

        // Creating a brand new custom exercise replaces the card's exercise.
        await tester.tap(changeButtonFor('Bench Press'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(TextField),
          ),
          'Cable Fly',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text("Create 'Cable Fly'"));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ChoiceChip, 'Chest'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
        await tester.pumpAndSettle();

        expect(find.text('Cable Fly'), findsOneWidget);
        expect(find.text('Bench Press'), findsNothing);
        expect(find.text('Changed to Cable Fly'), findsOneWidget);

        // Creating a custom exercise whose trimmed/casefolded name matches Squat
        // (already in the routine) changes nothing and shows a snack bar.
        await tester.tap(changeButtonFor('Cable Fly'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(TextField),
          ),
          '  squat  ',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text("Create 'squat'"));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ChoiceChip, 'Quads'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
        await tester.pumpAndSettle();

        expect(find.text('Cable Fly'), findsOneWidget);
        expect(find.text('Squat is already in this routine'), findsOneWidget);
      },
    );

    testWidgets(
      'Add exercise shows Add exercise title and disables exercises already in routine',
      (tester) async {
        await pumpRealApp(tester);
        await openEditRoutine(tester, 'Push A');

        await tester.tap(find.text('Add exercise'));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('Add exercise'),
          ),
          findsOneWidget,
        );
        expect(find.text('Already in this routine'), findsNWidgets(2));
        final benchTile = find.ancestor(
          of: find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('Bench Press'),
          ),
          matching: find.byType(ListTile),
        );
        expect(tester.widget<ListTile>(benchTile).enabled, isFalse);

        await tester.tap(benchTile);
        await tester.pumpAndSettle();
        expect(
          find.text('Bench Press'),
          findsNWidgets(2),
        ); // 1 in editor + 1 in open sheet
        expect(find.byType(BottomSheet), findsOneWidget);
      },
    );

    testWidgets(
      'deleting one of two cards of the same exercise keeps the right numbers on the remaining card',
      (tester) async {
        await pumpRealApp(
          tester,
          routines: [
            {
              'id': 'r-dup',
              'name': 'Dup Test',
              'exercises': [
                {
                  'id': 're-1',
                  'exercise_id': 'ex-bench',
                  'name': 'Bench Press',
                  'muscle_group': 'chest',
                  'sort_order': 1,
                  'target_sets': 3,
                  'target_reps_min': 8,
                  'target_reps_max': 10,
                  'start_weight_kg': 50.0,
                },
                {
                  'id': 're-2',
                  'exercise_id': 'ex-bench',
                  'name': 'Bench Press',
                  'muscle_group': 'chest',
                  'sort_order': 2,
                  'target_sets': 5,
                  'target_reps_min': 4,
                  'target_reps_max': 6,
                  'start_weight_kg': 80.0,
                },
              ],
            },
          ],
        );
        await openEditRoutine(tester, 'Dup Test');

        expect(textOf(tester, cardNumberField(0, 0)), '3');
        expect(textOf(tester, cardNumberField(1, 0)), '5');
        expect(textOf(tester, cardNumberField(1, 3)), '80.0');

        await tester.tap(find.byTooltip('Remove exercise').first);
        await tester.pumpAndSettle();

        expect(textOf(tester, cardNumberField(0, 0)), '5');
        expect(textOf(tester, cardNumberField(0, 1)), '4');
        expect(textOf(tester, cardNumberField(0, 2)), '6');
        expect(textOf(tester, cardNumberField(0, 3)), '80.0');
      },
    );

    testWidgets(
      'change area semantics announce button, label once, and muscle group',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          await pumpRealApp(
            tester,
            routines: [
              _twoExerciseRoutine(
                firstExerciseId: 'ex-incline',
                firstName: 'Incline Dumbbell Press',
                firstMuscle: 'chest',
              ),
            ],
          );
          await openEditRoutine(tester, 'Push A');

          final changeButton = changeButtonFor('Incline Dumbbell Press');
          final node = tester.getSemantics(changeButton);
          expect(node.flagsCollection.isButton, isTrue);
          expect(node.label, contains('Change Incline Dumbbell Press'));
          expect(node.label, contains('Chest'));
          // Name appears only once (not read twice).
          final matches = RegExp(
            'Incline Dumbbell Press',
          ).allMatches(node.label);
          expect(matches, hasLength(1));
        } finally {
          handle.dispose();
        }
      },
    );
  });

  group('Change exercise layout (360x640)', () {
    setUpAll(loadSdkFonts);

    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets(
        'card and change sheet have no overflow and >= 48dp targets at ${scale}x',
        (tester) async {
          await pumpRealApp(
            tester,
            size: const Size(360, 640),
            textScale: scale,
            routines: [
              _twoExerciseRoutine(
                firstExerciseId: 'ex-incline',
                firstName: 'Incline Dumbbell Press',
                firstMuscle: 'chest',
              ),
            ],
            extraExercises: [
              {
                'id': 'ex-incline',
                'name': 'Incline Dumbbell Press',
                'muscle_group': 'chest',
              },
            ],
          );
          await openEditRoutine(tester, 'Push A');
          expectNoOverflow(tester);

          expectMinTapTarget(tester, changeButtonFor('Incline Dumbbell Press'));
          expectMinTapTarget(tester, find.byTooltip('Remove exercise'));
          expectMinTapTarget(tester, find.byTooltip('Reorder'));

          await tester.tap(changeButtonFor('Incline Dumbbell Press'));
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
          expect(find.text('Already in this routine'), findsWidgets);
        },
      );
    }
  });
}
