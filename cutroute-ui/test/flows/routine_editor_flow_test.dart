import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/core/widgets/kinetic_button.dart';
import 'package:cutroute/features/routines/routine_editor_controller.dart';
import 'package:cutroute/main.dart';
import 'package:cutroute/screens/routine_editor_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/fake_backend.dart';

Map<String, dynamic> _routineJson(String id, String name, {String? notes}) => {
  'id': id,
  'name': name,
  'notes': notes,
  'exercises': [
    {
      'id': 're-$id',
      'exercise_id': 'ex-bench',
      'name': 'Bench Press',
      'muscle_group': 'chest',
      'sort_order': 1,
      'target_sets': 4,
      'target_reps_min': 6,
      'target_reps_max': 8,
      'start_weight_kg': 62.5,
    },
  ],
};

void main() {
  late FakeBackend backend;
  late ProviderContainer container;

  Future<void> pumpApp(
    WidgetTester tester, {
    List<Map<String, dynamic>>? routines,
  }) async {
    backend = FakeBackend([
      FakeUser(
        email: 'a@example.com',
        accessToken: 'tok-a',
        routines: routines ?? [],
      ),
    ]);
    container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(
          InMemoryTokenStore(const Tokens(access: 'tok-a', refresh: 'ref-a')),
        ),
        timezoneProvider.overrideWithValue(() async => 'UTC'),
      ],
    );
    addTearDown(container.dispose);
    container.read(apiClientProvider).dio.httpClientAdapter = backend;

    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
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

  Future<void> openNewRoutine(WidgetTester tester) async {
    final first = find.text('Add new routine');
    await tester.tap(first.evaluate().isNotEmpty ? first : find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.byType(RoutineEditorScreen), findsOneWidget);
  }

  Future<void> addBenchPress(WidgetTester tester) async {
    await tester.tap(find.text('Add exercise').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bench Press'));
    await tester.pumpAndSettle();
  }

  Finder nameField() => find.byType(TextFormField).first;

  /// The editor's number fields in card order: sets, min reps, max reps, kg.
  Finder numberField(int i) => find.byType(TextFormField).at(2 + i);

  Future<void> openRoutineSheet(WidgetTester tester, String name) async {
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
  }

  String textOf(WidgetTester tester, Finder field) => tester
      .widget<EditableText>(
        find.descendant(of: field, matching: find.byType(EditableText)),
      )
      .controller
      .text;

  Finder saveButton() => find.byType(KineticButton);

  group('Routine editor: draft', () {
    testWidgets(
      'after saving, the next New Routine opens empty and unsaveable',
      (tester) async {
        await pumpApp(tester);
        await openNewRoutine(tester);
        await tester.enterText(nameField(), 'Push Day');
        await addBenchPress(tester);
        await tester.tap(find.text('Save routine'));
        await tester.pumpAndSettle();

        expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
        expect(backend.createBodies, hasLength(1));
        expect(find.text('Push Day'), findsOneWidget);

        await openNewRoutine(tester);

        expect(textOf(tester, nameField()), isEmpty);
        expect(find.text('No exercises added yet'), findsOneWidget);
        expect(tester.widget<KineticButton>(saveButton()).onPressed, isNull);
        expect(backend.createBodies, hasLength(1));
      },
    );

    testWidgets('pressing Save twice quickly sends one request', (
      tester,
    ) async {
      await pumpApp(tester);
      backend.holdCreate = Completer<void>();
      await openNewRoutine(tester);
      await tester.enterText(nameField(), 'Push Day');
      await addBenchPress(tester);

      await tester.tap(find.text('Save routine'));
      await tester.pump();
      await tester.tap(find.byType(KineticButton), warnIfMissed: false);
      await tester.pump();
      expect(tester.widget<KineticButton>(saveButton()).isLoading, isTrue);

      backend.holdCreate!.complete();
      await tester.pumpAndSettle();

      expect(backend.createBodies, hasLength(1));
    });

    testWidgets('sign-out throws away an unsaved draft', (tester) async {
      await pumpApp(tester);
      container
          .read(routineEditorControllerProvider.notifier)
          .setName('Left behind');

      await tester.tap(find.byTooltip('Profile and settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();

      expect(container.read(routineEditorControllerProvider).name, isEmpty);
    });
  });

  group('Routine editor: edit and delete', () {
    testWidgets('Edit loads the routine and Save updates it', (tester) async {
      await pumpApp(
        tester,
        routines: [_routineJson('r-1', 'Push A', notes: 'Warm up')],
      );
      await openRoutineSheet(tester, 'Push A');
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      expect(find.byType(RoutineEditorScreen), findsOneWidget);
      expect(find.text('Edit routine'), findsOneWidget);
      expect(textOf(tester, nameField()), 'Push A');
      expect(find.text('Bench Press'), findsOneWidget);
      expect(textOf(tester, numberField(0)), '4');
      expect(textOf(tester, numberField(3)), '62.5');

      await tester.enterText(nameField(), 'Push B');
      await tester.enterText(numberField(0), '5');
      await tester.pump();
      await tester.tap(find.text('Save routine'));
      await tester.pumpAndSettle();

      expect(backend.createBodies, isEmpty);
      expect(backend.updateBodies, hasLength(1));
      expect(backend.updateBodies.single['name'], 'Push B');
      final sent = backend.updateBodies.single['exercises'] as List;
      expect((sent.single as Map)['target_sets'], 5);
      expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
      expect(find.text('Push B'), findsOneWidget);
      expect(find.text('Push A'), findsNothing);
    });

    testWidgets('Delete asks first; Cancel keeps the routine', (tester) async {
      await pumpApp(tester, routines: [_routineJson('r-1', 'Push A')]);
      await openRoutineSheet(tester, 'Push A');
      await tester.tap(find.text('Delete routine'));
      await tester.pumpAndSettle();

      expect(find.text('Delete Push A?'), findsOneWidget);
      expect(find.text('Past workouts keep their history.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(backend.deletedIds, isEmpty);
      expect(find.text('Push A'), findsWidgets);
    });

    testWidgets('Delete confirmed removes the routine', (tester) async {
      await pumpApp(tester, routines: [_routineJson('r-1', 'Push A')]);
      await openRoutineSheet(tester, 'Push A');
      await tester.tap(find.text('Delete routine'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(backend.deletedIds, ['r-1']);
      expect(find.text('Push A'), findsNothing);
      expect(
        find.text(
          'No routines yet. Build your first program to start tracking.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a failed delete shows a plain error and keeps the routine', (
      tester,
    ) async {
      await pumpApp(tester, routines: [_routineJson('r-1', 'Push A')]);
      backend.failRoutineDelete = true;
      await openRoutineSheet(tester, 'Push A');
      await tester.tap(find.text('Delete routine'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Something went wrong on our side. Please try again in a moment.',
        ),
        findsOneWidget,
      );
      expect(find.text('Push A'), findsWidgets);
    });

    testWidgets(
      'deleting an already-gone routine (404) closes sheet, refreshes list, and shows snackbar',
      (tester) async {
        await pumpApp(tester, routines: [_routineJson('r-1', 'Push A')]);
        // Simulate another device already deleting r-1 on the server.
        backend.usersByEmail['a@example.com']!.routines.clear();
        await openRoutineSheet(tester, 'Push A');
        await tester.tap(find.text('Delete routine'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
        await tester.pumpAndSettle();

        expect(find.text('Delete routine'), findsNothing);
        expect(find.text('Push A'), findsNothing);
        expect(find.text('That routine was already deleted.'), findsOneWidget);
      },
    );
  });

  group('Routine editor: leaving with unsaved changes', () {
    testWidgets('back asks, Keep editing stays, Discard leaves', (
      tester,
    ) async {
      await pumpApp(tester);
      await openNewRoutine(tester);
      await tester.enterText(nameField(), 'Half done');
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);

      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.byType(RoutineEditorScreen), findsOneWidget);
      expect(textOf(tester, nameField()), 'Half done');

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(RoutineEditorScreen), findsNothing);
      expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);

      // The discarded draft does not come back.
      await openNewRoutine(tester);
      expect(textOf(tester, nameField()), isEmpty);
    });

    testWidgets('the app bar back button asks too', (tester) async {
      await pumpApp(tester);
      await openNewRoutine(tester);
      await tester.enterText(nameField(), 'Half done');
      await tester.pump();

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(find.text('Discard changes?'), findsOneWidget);
    });

    testWidgets('no question when nothing changed', (tester) async {
      await pumpApp(tester);
      await openNewRoutine(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
    });

    testWidgets('no question when an unchanged routine is opened for editing', (
      tester,
    ) async {
      await pumpApp(tester, routines: [_routineJson('r-1', 'Push A')]);
      await openRoutineSheet(tester, 'Push A');
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
    });
  });

  group('Routine editor: number validation', () {
    Future<void> openWithExercise(WidgetTester tester) async {
      await pumpApp(tester);
      await openNewRoutine(tester);
      await tester.enterText(nameField(), 'Push Day');
      await addBenchPress(tester);
      expect(tester.widget<KineticButton>(saveButton()).onPressed, isNotNull);
    }

    testWidgets('sets above 20 show a message and keep Save disabled', (
      tester,
    ) async {
      await openWithExercise(tester);
      await tester.enterText(numberField(0), '25');
      await tester.pump();

      expect(find.text('Use 1 to 20 sets.'), findsOneWidget);
      expect(tester.widget<KineticButton>(saveButton()).onPressed, isNull);

      await tester.enterText(numberField(0), '20');
      await tester.pump();
      expect(find.text('Use 1 to 20 sets.'), findsNothing);
      expect(tester.widget<KineticButton>(saveButton()).onPressed, isNotNull);
    });

    testWidgets('zero sets and empty sets are not allowed', (tester) async {
      await openWithExercise(tester);
      await tester.enterText(numberField(0), '0');
      await tester.pump();
      expect(find.text('Use 1 to 20 sets.'), findsOneWidget);
      await tester.enterText(numberField(0), '');
      await tester.pump();
      expect(find.text('Use 1 to 20 sets.'), findsOneWidget);
      expect(tester.widget<KineticButton>(saveButton()).onPressed, isNull);
    });

    testWidgets('reps accept digits only and stop at 100', (tester) async {
      await openWithExercise(tester);
      await tester.enterText(numberField(1), '1a2');
      await tester.pump();
      expect(textOf(tester, numberField(1)), '12');

      await tester.enterText(numberField(2), '101');
      await tester.pump();
      expect(find.text('Use 0 to 100 reps.'), findsOneWidget);
      expect(tester.widget<KineticButton>(saveButton()).onPressed, isNull);
    });

    testWidgets('a comma weight like 62,5 is saved as 62.5', (tester) async {
      await openWithExercise(tester);
      await tester.enterText(numberField(3), '62,5');
      await tester.pump();
      expect(find.textContaining('Use 0 to 1000'), findsNothing);

      await tester.tap(find.text('Save routine'));
      await tester.pumpAndSettle();

      final sent = backend.createBodies.single['exercises'] as List;
      expect((sent.single as Map)['start_weight_kg'], 62.5);
    });

    testWidgets('weights over 1000 or with two separators are refused', (
      tester,
    ) async {
      await openWithExercise(tester);
      await tester.enterText(numberField(3), '1001');
      await tester.pump();
      expect(find.text('Use 0 to 1000 kg, for example 62.5.'), findsOneWidget);
      expect(tester.widget<KineticButton>(saveButton()).onPressed, isNull);

      await tester.enterText(numberField(3), '1.2.3');
      await tester.pump();
      expect(find.text('Use 0 to 1000 kg, for example 62.5.'), findsOneWidget);
    });

    testWidgets('a number left invalid survives a reorder-free rebuild', (
      tester,
    ) async {
      await openWithExercise(tester);
      await tester.enterText(numberField(0), '25');
      await tester.pump();
      await tester.tap(find.text('Add exercise').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Squat'));
      await tester.pumpAndSettle();

      expect(find.text('Use 1 to 20 sets.'), findsOneWidget);
      expect(tester.widget<KineticButton>(saveButton()).onPressed, isNull);
    });

    testWidgets('a server 422 shows plain words, never raw JSON', (
      tester,
    ) async {
      await openWithExercise(tester);
      backend.failRoutineSaveWith422 = true;

      await tester.tap(find.text('Save routine'));
      await tester.pumpAndSettle();

      expect(
        find.text('Input should be less than or equal to 20'),
        findsOneWidget,
      );
      expect(find.textContaining('{'), findsNothing);
      expect(find.textContaining('detail'), findsNothing);
      expect(find.byType(RoutineEditorScreen), findsOneWidget);
    });
  });
}
